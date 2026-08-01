-- Migration: Per-file document category for the files module.
-- Restores the legacy filechain FILE_CATEGORIES concept as a proper enum on
-- private.file_metadata, exposes it through api.file_metadata, and threads it
-- through api.register_file (defaults to 'Other' so existing callers — the
-- application-detail AddFileDialog flow — keep working unchanged).

-- ══════════════════════════════════════════════════════════════════════════════
-- ENUM + COLUMN
-- ══════════════════════════════════════════════════════════════════════════════

CREATE TYPE private.file_category AS ENUM (
  'Specification',
  'Claims',
  'Abstract',
  'Drawings',
  'Declaration',
  'Assignment',
  'Power of Attorney',
  'Priority Document',
  'Other'
);

ALTER TABLE private.file_metadata
  ADD COLUMN category private.file_category NOT NULL DEFAULT 'Other';

-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEW
-- The view lists columns explicitly, so it must be regenerated to surface the
-- new column (CREATE OR REPLACE cannot change a view's column set — drop and
-- recreate with the same security_invoker posture and grants).
-- ══════════════════════════════════════════════════════════════════════════════

DROP VIEW api.file_metadata;

CREATE VIEW api.file_metadata
  WITH (security_invoker = on) AS
  SELECT file_id, application_id, uploader_id, file_name, mime_type, size,
         storage_path, original_hash, file_nonce, current_version, category,
         is_archived, archived_at, created_at, updated_at
  FROM private.file_metadata
  WHERE is_archived = false;

GRANT SELECT ON api.file_metadata TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.file_metadata TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- REGISTER RPC
-- New optional p_category parameter. The old 10-argument function is dropped
-- first: keeping it alongside an 11-argument overload with a defaulted tail
-- parameter would make 10-argument calls ambiguous for PostgREST.
-- ══════════════════════════════════════════════════════════════════════════════

DROP FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb);

CREATE FUNCTION api.register_file(
  p_file_id uuid,
  p_application_id uuid,
  p_file_name text,
  p_mime_type text,
  p_size bigint,
  p_storage_path text,
  p_original_hash text,
  p_file_nonce text,
  p_dek_entries jsonb,
  p_ledger jsonb,
  p_category private.file_category DEFAULT 'Other'
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = private, public
AS $$
BEGIN
  INSERT INTO private.file_metadata (
    file_id, application_id, uploader_id, file_name, mime_type, size,
    storage_path, original_hash, file_nonce, current_version, category
  ) VALUES (
    p_file_id, p_application_id, (SELECT auth.uid()), p_file_name, p_mime_type,
    p_size, p_storage_path, p_original_hash, p_file_nonce, 1, p_category
  );

  INSERT INTO private.file_dek (file_id, user_id, encrypted_dek, dek_nonce, ephemeral_public_key)
  SELECT p_file_id,
         (e->>'user_id')::uuid,
         e->>'encrypted_dek',
         e->>'dek_nonce',
         e->>'ephemeral_public_key'
  FROM jsonb_array_elements(p_dek_entries) AS e;

  INSERT INTO private.file_ledger (
    file_id, sequence, previous_block, hash, uploader_id, timestamp_ms, file_hash
  ) VALUES (
    p_file_id, 1, '0', p_ledger->>'hash', (SELECT auth.uid()),
    (p_ledger->>'timestamp_ms')::bigint, p_original_hash
  );
END;
$$;

REVOKE ALL ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb, private.file_category) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb, private.file_category) TO authenticated;
