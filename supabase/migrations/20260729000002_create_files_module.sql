-- Migration: Files module — file_metadata, file_dek, file_ledger, storage bucket,
-- api views, RLS policies, atomic register RPCs, key directory, cascade archive
-- trigger, files.share permission seed.
--
-- Zero-knowledge design:
--   * Rows store ONLY ciphertext-adjacent metadata (wrapped DEKs, nonces, hashes).
--     Plaintext files and unwrapped keys never reach the server.
--   * Access is governed by envelope encryption (file_dek) + RBAC + team scoping:
--     a user sees a file's metadata when they uploaded it, administer the system,
--     belong to the parent application's team, or hold a wrapped DEK.
--   * Cross-table RLS checks go through SECURITY DEFINER boolean helpers — this
--     breaks policy recursion (file_metadata ↔ file_dek) the same way
--     has_permission() does for the RBAC graph.
--   * Storage objects live in a private bucket; every read requires a
--     policy-checked signed URL (zero unauthenticated reads).

-- ══════════════════════════════════════════════════════════════════════════════
-- TABLES
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── file_metadata ────────────────────────────────────────────────────────────
-- One row per logical document; always points at the CURRENT version blob.
-- Old version blobs stay in storage at their versioned paths so the ledger
-- hash chain remains verifiable.

CREATE TABLE private.file_metadata (
  file_id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id  uuid        NOT NULL REFERENCES private.ip_applications(application_id) ON DELETE RESTRICT,
  uploader_id     uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE RESTRICT,
  file_name       text        NOT NULL CHECK (char_length(file_name) BETWEEN 1 AND 255),
  mime_type       text        NOT NULL DEFAULT 'application/octet-stream',
  size            bigint      NOT NULL CHECK (size >= 0),
  storage_path    text        NOT NULL UNIQUE,
  original_hash   text        NOT NULL CHECK (original_hash ~ '^[0-9a-f]{64}$'),
  file_nonce      text        NOT NULL CHECK (file_nonce ~ '^[0-9a-f]{24}$'),
  current_version integer     NOT NULL DEFAULT 1 CHECK (current_version >= 1),
  is_archived     boolean     NOT NULL DEFAULT false,
  archived_at     timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.file_metadata ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_metadata_application ON private.file_metadata(application_id);
CREATE INDEX idx_file_metadata_uploader ON private.file_metadata(uploader_id);
CREATE INDEX idx_file_metadata_active ON private.file_metadata(is_archived) WHERE is_archived = false;

CREATE TRIGGER file_metadata_set_updated_at
  BEFORE UPDATE ON private.file_metadata
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- ─── file_dek (wrapped per-user Data Encryption Keys) ─────────────────────────

CREATE TABLE private.file_dek (
  dek_id               uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  file_id              uuid        NOT NULL REFERENCES private.file_metadata(file_id) ON DELETE CASCADE,
  user_id              uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  encrypted_dek        text        NOT NULL,
  dek_nonce            text        NOT NULL,
  ephemeral_public_key text        NOT NULL,
  created_at           timestamptz NOT NULL DEFAULT now(),
  UNIQUE (file_id, user_id)
);

ALTER TABLE private.file_dek ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_dek_user ON private.file_dek(user_id);

-- ─── file_ledger (append-only version hash chain) ─────────────────────────────
-- hash = sha256("{uploader_id}-{timestamp_ms}-{file_hash}-{previous_block}").
-- The signature inputs (uploader_id, timestamp_ms, file_hash) are stored so the
-- chain can be fully recomputed client-side. No UPDATE/DELETE anywhere.

CREATE TABLE private.file_ledger (
  block_id       uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  file_id        uuid        NOT NULL REFERENCES private.file_metadata(file_id) ON DELETE CASCADE,
  sequence       integer     NOT NULL CHECK (sequence >= 1),
  previous_block text        NOT NULL DEFAULT '0',
  hash           text        NOT NULL CHECK (hash ~ '^[0-9a-f]{64}$'),
  uploader_id    uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE RESTRICT,
  timestamp_ms   bigint      NOT NULL,
  file_hash      text        NOT NULL CHECK (file_hash ~ '^[0-9a-f]{64}$'),
  created_at     timestamptz NOT NULL DEFAULT now(),
  UNIQUE (file_id, sequence)
);

ALTER TABLE private.file_ledger ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_ledger_file ON private.file_ledger(file_id);

-- ─── Grants on private tables ─────────────────────────────────────────────────
-- No DELETE for authenticated (archive-only). file_dek/file_ledger are
-- insert-once: no UPDATE grant either.

GRANT SELECT, INSERT, UPDATE ON private.file_metadata TO authenticated;
GRANT SELECT, INSERT ON private.file_dek TO authenticated;
GRANT SELECT, INSERT ON private.file_ledger TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_metadata TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_dek TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_ledger TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- RLS HELPER FUNCTIONS
-- SECURITY DEFINER required: policies on file_metadata and file_dek reference
-- each other's tables; evaluating them under invoker rights would recurse.
-- Boolean-return only, pinned search_path — same trust pattern as
-- private.has_permission().
-- ══════════════════════════════════════════════════════════════════════════════

CREATE FUNCTION private.is_file_uploader(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM private.file_metadata fm
    WHERE fm.file_id = p_file_id
      AND fm.uploader_id = p_user_id
  );
$$;

REVOKE ALL ON FUNCTION private.is_file_uploader(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_file_uploader(uuid, uuid) TO authenticated;

CREATE FUNCTION private.has_file_dek(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM private.file_dek d
    WHERE d.file_id = p_file_id
      AND d.user_id = p_user_id
  );
$$;

REVOKE ALL ON FUNCTION private.has_file_dek(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.has_file_dek(uuid, uuid) TO authenticated;

-- Write-level access: uploader, System Admin, or a member of the team the
-- parent application is assigned to.
CREATE FUNCTION private.can_write_file(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.file_metadata fm
    JOIN private.ip_applications a ON a.application_id = fm.application_id
    JOIN private.user_profiles up ON up.user_id = p_user_id
    WHERE fm.file_id = p_file_id
      AND (
        fm.uploader_id = p_user_id
        OR up.role = 'System Admin'
        OR a.team_assigned = up.role
      )
  );
$$;

REVOKE ALL ON FUNCTION private.can_write_file(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_write_file(uuid, uuid) TO authenticated;

-- Read-level access: write access OR holding a wrapped DEK (envelope grant).
CREATE FUNCTION private.can_access_file(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT private.can_write_file(p_file_id, p_user_id)
      OR private.has_file_dek(p_file_id, p_user_id);
$$;

REVOKE ALL ON FUNCTION private.can_access_file(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_access_file(uuid, uuid) TO authenticated;

-- Upload-target check for a brand-new file: the parent application must be
-- manageable by the caller (System Admin or assigned team).
CREATE FUNCTION private.can_manage_application_files(p_application_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.ip_applications a
    JOIN private.user_profiles up ON up.user_id = p_user_id
    WHERE a.application_id = p_application_id
      AND (up.role = 'System Admin' OR a.team_assigned = up.role)
  );
$$;

REVOKE ALL ON FUNCTION private.can_manage_application_files(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_manage_application_files(uuid, uuid) TO authenticated;

-- Metadata-existence check that bypasses RLS (storage INSERT policy must not
-- treat an RLS-hidden row as "new file" and allow path squatting).
CREATE FUNCTION private.file_metadata_exists(p_file_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM private.file_metadata fm WHERE fm.file_id = p_file_id
  );
$$;

REVOKE ALL ON FUNCTION private.file_metadata_exists(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.file_metadata_exists(uuid) TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- RLS POLICIES
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── file_metadata ────────────────────────────────────────────────────────────

CREATE POLICY "file_metadata_select" ON private.file_metadata
  FOR SELECT TO authenticated
  USING (
    private.has_permission((SELECT auth.uid()), 'files.view')
    AND private.can_access_file(file_id, (SELECT auth.uid()))
  );

CREATE POLICY "file_metadata_insert" ON private.file_metadata
  FOR INSERT TO authenticated
  WITH CHECK (
    private.has_permission((SELECT auth.uid()), 'files.upload')
    AND uploader_id = (SELECT auth.uid())
    AND private.can_manage_application_files(application_id, (SELECT auth.uid()))
  );

-- One UPDATE policy covers revision pointers and archiving; the app layer
-- decides which columns it writes.
CREATE POLICY "file_metadata_update" ON private.file_metadata
  FOR UPDATE TO authenticated
  USING (
    (
      private.has_permission((SELECT auth.uid()), 'files.upload')
      OR private.has_permission((SELECT auth.uid()), 'files.revision')
      OR private.has_permission((SELECT auth.uid()), 'files.archive')
    )
    AND private.can_write_file(file_id, (SELECT auth.uid()))
  )
  WITH CHECK (
    (
      private.has_permission((SELECT auth.uid()), 'files.upload')
      OR private.has_permission((SELECT auth.uid()), 'files.revision')
      OR private.has_permission((SELECT auth.uid()), 'files.archive')
    )
    AND private.can_write_file(file_id, (SELECT auth.uid()))
  );

-- ─── file_dek ─────────────────────────────────────────────────────────────────
-- Users read their own wrapped DEKs; uploaders/admins read the access list.

CREATE POLICY "file_dek_select" ON private.file_dek
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR private.is_file_uploader(file_id, (SELECT auth.uid()))
    OR private.current_user_role() = 'System Admin'
  );

-- Uploaders seed the initial DEK set; files.share holders extend it.
CREATE POLICY "file_dek_insert" ON private.file_dek
  FOR INSERT TO authenticated
  WITH CHECK (
    private.is_file_uploader(file_id, (SELECT auth.uid()))
    OR (
      private.has_permission((SELECT auth.uid()), 'files.share')
      AND private.can_write_file(file_id, (SELECT auth.uid()))
    )
  );

-- No UPDATE/DELETE policies: access grants are append-only (revocation is a
-- future service-role concern).

-- ─── file_ledger ──────────────────────────────────────────────────────────────

CREATE POLICY "file_ledger_select" ON private.file_ledger
  FOR SELECT TO authenticated
  USING (
    private.has_permission((SELECT auth.uid()), 'files.view')
    AND private.can_access_file(file_id, (SELECT auth.uid()))
  );

CREATE POLICY "file_ledger_insert" ON private.file_ledger
  FOR INSERT TO authenticated
  WITH CHECK (
    (
      private.has_permission((SELECT auth.uid()), 'files.upload')
      OR private.has_permission((SELECT auth.uid()), 'files.revision')
    )
    AND private.can_write_file(file_id, (SELECT auth.uid()))
    AND uploader_id = (SELECT auth.uid())
  );

-- No UPDATE/DELETE policies: the ledger is append-only by construction.

-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEWS (security_invoker = on — RLS on private tables always applies)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.file_metadata
  WITH (security_invoker = on) AS
  SELECT file_id, application_id, uploader_id, file_name, mime_type, size,
         storage_path, original_hash, file_nonce, current_version,
         is_archived, archived_at, created_at, updated_at
  FROM private.file_metadata
  WHERE is_archived = false;

CREATE VIEW api.file_dek
  WITH (security_invoker = on) AS
  SELECT dek_id, file_id, user_id, encrypted_dek, dek_nonce,
         ephemeral_public_key, created_at
  FROM private.file_dek;

CREATE VIEW api.file_ledger
  WITH (security_invoker = on) AS
  SELECT block_id, file_id, sequence, previous_block, hash, uploader_id,
         timestamp_ms, file_hash, created_at
  FROM private.file_ledger;

GRANT SELECT ON api.file_metadata TO authenticated, service_role;
GRANT SELECT ON api.file_dek TO authenticated, service_role;
GRANT SELECT ON api.file_ledger TO authenticated, service_role;

GRANT INSERT, UPDATE ON api.file_metadata TO authenticated, service_role;
GRANT INSERT ON api.file_dek TO authenticated, service_role;
GRANT INSERT ON api.file_ledger TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- REGISTER RPCs
-- Multi-table writes wrapped in one atomic call. SECURITY INVOKER: table RLS
-- still gates every statement (upload permission, team scope, uploader match).
-- ══════════════════════════════════════════════════════════════════════════════

-- Atomic file registration: metadata row + wrapped DEK set + genesis ledger block.
-- p_dek_entries: [{"user_id","encrypted_dek","dek_nonce","ephemeral_public_key"}]
-- p_ledger:      {"hash","timestamp_ms"} (previous_block is always '0' for v1)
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
  p_ledger jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = private, public
AS $$
BEGIN
  INSERT INTO private.file_metadata (
    file_id, application_id, uploader_id, file_name, mime_type, size,
    storage_path, original_hash, file_nonce, current_version
  ) VALUES (
    p_file_id, p_application_id, (SELECT auth.uid()), p_file_name, p_mime_type,
    p_size, p_storage_path, p_original_hash, p_file_nonce, 1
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

REVOKE ALL ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.register_file(uuid, uuid, text, text, bigint, text, text, text, jsonb, jsonb) TO authenticated;

-- Atomic revision: bump metadata pointer + append the next ledger block.
-- p_ledger: {"sequence","previous_block","hash","timestamp_ms"}
CREATE FUNCTION api.register_file_revision(
  p_file_id uuid,
  p_size bigint,
  p_storage_path text,
  p_original_hash text,
  p_file_nonce text,
  p_ledger jsonb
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

REVOKE ALL ON FUNCTION api.register_file_revision(uuid, bigint, text, text, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.register_file_revision(uuid, bigint, text, text, text, jsonb) TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- KEY DIRECTORY
-- SECURITY DEFINER required: user_secret RLS is strictly own-row, but public
-- keys are safe to publish by design (they can only encrypt, never decrypt).
-- Returns active users who HAVE an encryption keypair (the only valid share
-- targets). No secret material is exposed.
-- ══════════════════════════════════════════════════════════════════════════════

CREATE FUNCTION api.list_key_directory()
RETURNS TABLE (
  user_id uuid,
  public_key text,
  first_name text,
  middle_name text,
  last_name text,
  role text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT up.user_id, us.public_key, up.first_name, up.middle_name, up.last_name, up.role
  FROM private.user_profiles up
  JOIN private.user_secret us ON us.user_id = up.user_id
  WHERE up.is_active = true
  ORDER BY up.last_name NULLS LAST, up.first_name NULLS LAST;
$$;

REVOKE ALL ON FUNCTION api.list_key_directory() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_key_directory() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- CASCADE ARCHIVE TRIGGER
-- Archiving/restoring an application cascades to its files. SECURITY DEFINER:
-- the archiving actor may hold applications.archive without files.archive, and
-- the cascade must not silently no-op under invoker rights.
-- ══════════════════════════════════════════════════════════════════════════════

CREATE FUNCTION private.cascade_archive_application_files()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.is_archived IS DISTINCT FROM OLD.is_archived THEN
    UPDATE private.file_metadata
    SET is_archived = NEW.is_archived,
        archived_at = CASE WHEN NEW.is_archived THEN now() ELSE NULL END
    WHERE application_id = NEW.application_id
      AND is_archived IS DISTINCT FROM NEW.is_archived;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.cascade_archive_application_files() FROM PUBLIC;

CREATE TRIGGER ip_applications_cascade_archive_files
  AFTER UPDATE OF is_archived ON private.ip_applications
  FOR EACH ROW EXECUTE FUNCTION private.cascade_archive_application_files();

-- ══════════════════════════════════════════════════════════════════════════════
-- STORAGE: private bucket + object policies (zero unauthenticated reads)
-- Object path convention: "{file_id}/{version}" (e.g. "<uuid>/1"). Blobs are
-- immutable — a revision writes a NEW path, never overwrites.
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO storage.buckets (id, name, public)
VALUES ('application-files', 'application-files', false)
ON CONFLICT (id) DO NOTHING;

-- Downloads only via signed URLs issued to users with files.download who can
-- access the parent file's metadata (envelope / team / uploader / admin).
CREATE POLICY "application_files_select" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'application-files'
    AND name ~ '^[0-9a-f-]{36}/[0-9]+$'
    AND private.has_permission((SELECT auth.uid()), 'files.download')
    AND private.can_access_file((string_to_array(name, '/'))[1]::uuid, (SELECT auth.uid()))
  );

-- Uploads: files.upload (new file — metadata registered after the blob lands)
-- or files.revision (existing file — must already have write access).
CREATE POLICY "application_files_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'application-files'
    AND name ~ '^[0-9a-f-]{36}/[0-9]+$'
    AND (
      private.has_permission((SELECT auth.uid()), 'files.upload')
      OR private.has_permission((SELECT auth.uid()), 'files.revision')
    )
    AND (
      NOT private.file_metadata_exists((string_to_array(name, '/'))[1]::uuid)
      OR private.can_write_file((string_to_array(name, '/'))[1]::uuid, (SELECT auth.uid()))
    )
  );

-- Deletes: only the object's owner, only so a failed registration can roll
-- back its just-uploaded blob. No UPDATE policy — blobs are immutable.
CREATE POLICY "application_files_delete" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'application-files'
    AND owner_id = (SELECT auth.uid())::text
  );

-- ══════════════════════════════════════════════════════════════════════════════
-- SEED: files.share permission + team grants
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES ('files.share', 'Share Files', 'Share file access with other users.', 'Files', 305)
ON CONFLICT (key) DO NOTHING;

INSERT INTO private.role_permissions (role, permission_id)
SELECT r.name, p.permission_id
FROM private.roles r, private.permissions p
WHERE p.key = 'files.share'
  AND r.name IN ('Patent Team', 'TM Team', 'Copyright Team')
ON CONFLICT DO NOTHING;
