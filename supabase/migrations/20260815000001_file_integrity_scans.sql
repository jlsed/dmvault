-- Migration: Storage integrity scans — ciphertext hashes + scan history.
-- Adds private.file_metadata.encrypted_hash (SHA-256 of the stored ciphertext,
-- recorded atomically at upload/revision time) so a server-side scanner can
-- verify blobs were not swapped WITHOUT decrypting them (zero-knowledge
-- preserved: a ciphertext hash reveals nothing about the plaintext).
--
-- Two history tables back the daily GitHub Actions scan
-- (scripts/integrity-scan.mjs → .github/workflows/integrity-scan.yml):
--   * private.file_integrity_scans         — one row per scan run
--   * private.file_integrity_scan_results  — one row per file per run
--
-- Only the service-role scanner writes; app users read through api views
-- gated on files.view. Result rows deliberately have NO file FK (file_name /
-- storage_path / version are denormalized) so history survives file purges.

-- ══════════════════════════════════════════════════════════════════════════════
-- CIPHERTEXT HASH COLUMN
-- Nullable: rows uploaded before this migration carry no baseline until the
-- one-off backfill (node scripts/integrity-scan.mjs --backfill) records it.
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE private.file_metadata
  ADD COLUMN encrypted_hash text
  CHECK (encrypted_hash IS NULL OR encrypted_hash ~ '^[0-9a-f]{64}$');

-- ══════════════════════════════════════════════════════════════════════════════
-- TABLES
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── file_integrity_scans (one row per scan run) ─────────────────────────────

CREATE TABLE private.file_integrity_scans (
  scan_id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  status            text        NOT NULL DEFAULT 'running'
                                CHECK (status IN ('running', 'completed', 'failed')),
  triggered_by      text        NOT NULL DEFAULT 'schedule'
                                CHECK (triggered_by IN ('schedule', 'manual')),
  started_at        timestamptz NOT NULL DEFAULT now(),
  completed_at      timestamptz,
  duration_seconds  integer     CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
  files_total       integer     NOT NULL DEFAULT 0,
  files_verified    integer     NOT NULL DEFAULT 0,
  files_mismatched  integer     NOT NULL DEFAULT 0,
  files_missing     integer     NOT NULL DEFAULT 0,
  files_errored     integer     NOT NULL DEFAULT 0,
  files_no_baseline integer     NOT NULL DEFAULT 0,
  error_message     text,
  created_at        timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.file_integrity_scans ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_integrity_scans_started
  ON private.file_integrity_scans(started_at DESC);

-- ─── file_integrity_scan_results (one row per file per run) ──────────────────
-- file_id has no FK on purpose: purged files must not erase their audit trail.

CREATE TABLE private.file_integrity_scan_results (
  result_id     uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  scan_id       uuid        NOT NULL REFERENCES private.file_integrity_scans(scan_id) ON DELETE CASCADE,
  file_id       uuid,
  file_name     text        NOT NULL,
  storage_path  text        NOT NULL,
  version       integer     NOT NULL CHECK (version >= 1),
  expected_hash text        CHECK (expected_hash IS NULL OR expected_hash ~ '^[0-9a-f]{64}$'),
  actual_hash   text        CHECK (actual_hash IS NULL OR actual_hash ~ '^[0-9a-f]{64}$'),
  status        text        NOT NULL
                            CHECK (status IN ('verified', 'mismatch', 'missing', 'error', 'no_baseline')),
  size_bytes    bigint      CHECK (size_bytes IS NULL OR size_bytes >= 0),
  error_message text,
  created_at    timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.file_integrity_scan_results ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_integrity_scan_results_scan
  ON private.file_integrity_scan_results(scan_id);
CREATE INDEX idx_file_integrity_scan_results_file
  ON private.file_integrity_scan_results(file_id);

-- ─── Grants on private tables ─────────────────────────────────────────────────
-- App users only ever READ scan history; the service-role scanner writes.

GRANT SELECT ON private.file_integrity_scans TO authenticated;
GRANT SELECT ON private.file_integrity_scan_results TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_integrity_scans TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_integrity_scan_results TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- RLS POLICIES
-- ══════════════════════════════════════════════════════════════════════════════

CREATE POLICY "file_integrity_scans_select" ON private.file_integrity_scans
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'files.view'));

CREATE POLICY "file_integrity_scan_results_select" ON private.file_integrity_scan_results
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'files.view'));

-- No INSERT/UPDATE/DELETE policies for authenticated: only the service-role
-- scanner (RLS-bypassed) records runs and results.


-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEWS (security_invoker = on — RLS on private tables always applies)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.file_integrity_scans
  WITH (security_invoker = on) AS
  SELECT scan_id, status, triggered_by, started_at, completed_at,
         duration_seconds, files_total, files_verified, files_mismatched,
         files_missing, files_errored, files_no_baseline, error_message,
         created_at
  FROM private.file_integrity_scans;

CREATE VIEW api.file_integrity_scan_results
  WITH (security_invoker = on) AS
  SELECT result_id, scan_id, file_id, file_name, storage_path, version,
         expected_hash, actual_hash, status, size_bytes, error_message,
         created_at
  FROM private.file_integrity_scan_results;

GRANT SELECT ON api.file_integrity_scans TO authenticated, service_role;
GRANT SELECT ON api.file_integrity_scan_results TO authenticated, service_role;

-- Scanner writes through the views (auto-updatable) like the other crons.
GRANT INSERT, UPDATE ON api.file_integrity_scans TO service_role;
GRANT INSERT ON api.file_integrity_scan_results TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEW: file_metadata — regenerated to surface encrypted_hash.
-- The view lists columns explicitly, so it must be dropped and recreated with
-- the same security_invoker posture and grants (CREATE OR REPLACE cannot
-- change a view's column set).
-- ══════════════════════════════════════════════════════════════════════════════

DROP VIEW api.file_metadata;

CREATE VIEW api.file_metadata
  WITH (security_invoker = on) AS
  SELECT file_id, application_id, uploader_id, file_name, mime_type, size,
         storage_path, original_hash, encrypted_hash, file_nonce,
         current_version, category, is_archived, archived_at, created_at,
         updated_at
  FROM private.file_metadata
  WHERE is_archived = false;

GRANT SELECT ON api.file_metadata TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.file_metadata TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- REGISTER RPCs — new optional p_encrypted_hash tail parameter.
-- The old overloads are dropped first: keeping them alongside defaulted-tail
-- replacements would make calls ambiguous for PostgREST (same maneuver as the
-- p_category migration). DEFAULT NULL keeps pre-deploy clients working until
-- the new upload bundle ships.
-- ══════════════════════════════════════════════════════════════════════════════

DROP FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb, private.file_category);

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
  p_category private.file_category DEFAULT 'Other',
  p_encrypted_hash text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = private, public
AS $$
BEGIN
  INSERT INTO private.file_metadata (
    file_id, application_id, uploader_id, file_name, mime_type, size,
    storage_path, original_hash, encrypted_hash, file_nonce, current_version,
    category
  ) VALUES (
    p_file_id, p_application_id, (SELECT auth.uid()), p_file_name, p_mime_type,
    p_size, p_storage_path, p_original_hash, p_encrypted_hash, p_file_nonce, 1,
    p_category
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

REVOKE ALL ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb, private.file_category, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb, private.file_category, text) TO authenticated;

DROP FUNCTION api.register_file_revision(uuid, bigint, text, text, text, jsonb);

CREATE FUNCTION api.register_file_revision(
  p_file_id uuid,
  p_size bigint,
  p_storage_path text,
  p_original_hash text,
  p_file_nonce text,
  p_ledger jsonb,
  p_encrypted_hash text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = private, public
AS $$
BEGIN
  UPDATE private.file_metadata
  SET size = p_size,
      storage_path = p_storage_path,
      original_hash = p_original_hash,
      encrypted_hash = p_encrypted_hash,
      file_nonce = p_file_nonce,
      current_version = current_version + 1
  WHERE file_id = p_file_id;

  -- RLS hid the row or it does not exist — surface as an error so the whole
  -- call rolls back instead of half-registering a revision.
  IF NOT FOUND THEN
    RAISE EXCEPTION 'File not found or not accessible';
  END IF;

  INSERT INTO private.file_ledger (
    file_id, sequence, previous_block, hash, uploader_id, timestamp_ms, file_hash
  ) VALUES (
    p_file_id,
    (p_ledger->>'sequence')::integer,
    p_ledger->>'previous_block',
    p_ledger->>'hash',
    (SELECT auth.uid()),
    (p_ledger->>'timestamp_ms')::bigint,
    p_original_hash
  );
END;
$$;

REVOKE ALL ON FUNCTION api.register_file_revision(uuid, bigint, text, text, text, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.register_file_revision(uuid, bigint, text, text, text, jsonb, text) TO authenticated;

