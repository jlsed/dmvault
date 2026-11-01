-- Migration: File integrity findings + investigation/resolution workflow
-- Applied 2026-11-01
--
-- The daily scanner (scripts/integrity-scan.mjs) already records immutable
-- per-run results. This migration adds the mutable queue that the Security
-- page resolves:
--
--   * private.file_integrity_findings — one active finding per file
--   * private.file_integrity_backup_checks — R2 snapshot blob checks
--   * security.view / security.file_quarantine / security.file_restore /
--     security.file_resolve permission seeds (no role grants; System Admin
--     resolves them through the has_permission bypass)
--   * Definitive read/write RPCs (two-tier DEFINER impl + INVOKER wrapper)
--   * Quarantine enforcement in storage + revision paths
--
-- Chain safety is explicit: nothing in this migration updates
-- file_ledger, file_metadata.original_hash, or current_version. A quarantine
-- is a findings-table status; resolving never rewrites history.

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Permission catalog
-- ─────────────────────────────────────────────────────────────────────────────

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES
  (
    'security.file_quarantine',
    'Quarantine Files',
    'Quarantine or release a file after an integrity finding.',
    'Security',
    1202
  ),
  (
    'security.file_restore',
    'Restore Files From Backup',
    'Restore an integrity-flagged file from a verified backup snapshot.',
    'Security',
    1203
  ),
  (
    'security.file_resolve',
    'Resolve File Integrity Findings',
    'Dismiss or otherwise resolve a file integrity finding.',
    'Security',
    1204
  )
ON CONFLICT (key) DO NOTHING;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Findings table
-- ─────────────────────────────────────────────────────────────────────────────

CREATE TABLE private.file_integrity_findings (
  finding_id             uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  file_id                uuid,
  application_id         uuid,
  file_name              text        NOT NULL
                                     CHECK (char_length(file_name) BETWEEN 1 AND 255),
  storage_path           text        NOT NULL
                                     CHECK (char_length(storage_path) BETWEEN 1 AND 500),
  version                integer     NOT NULL CHECK (version >= 1),
  kind                   text        NOT NULL
                                     CHECK (kind IN ('mismatch', 'missing', 'error')),
  expected_hash          text        CHECK (expected_hash IS NULL OR expected_hash ~ '^[0-9a-f]{64}$'),
  actual_hash            text        CHECK (actual_hash IS NULL OR actual_hash ~ '^[0-9a-f]{64}$'),
  first_detected_at      timestamptz NOT NULL DEFAULT now(),
  last_detected_at       timestamptz NOT NULL DEFAULT now(),
  detection_count        integer     NOT NULL DEFAULT 1 CHECK (detection_count >= 1),
  latest_scan_id         uuid        REFERENCES private.file_integrity_scans(scan_id) ON DELETE SET NULL,
  status                 text        NOT NULL DEFAULT 'open'
                                     CHECK (status IN ('open', 'quarantined', 'restoring', 'resolved', 'dismissed')),
  resolution             text        CHECK (resolution IS NULL OR resolution IN ('released', 'restored_from_backup', 'verification_passed', 'dismissed')),
  resolution_note        text        CHECK (resolution_note IS NULL OR char_length(resolution_note) <= 1000),
  restore_backup_folder  text        CHECK (restore_backup_folder IS NULL OR restore_backup_folder ~ '^\d{4}-\d{2}-\d{2}$'),
  resolved_by            uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  resolved_at            timestamptz,
  quarantined_at         timestamptz,
  quarantined_by         uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  quarantine_reason      text        CHECK (quarantine_reason IS NULL OR char_length(quarantine_reason) <= 500),
  created_at             timestamptz NOT NULL DEFAULT now(),
  updated_at             timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.file_integrity_findings ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_integrity_findings_status
  ON private.file_integrity_findings(status, last_detected_at DESC);

-- One active finding per file. Purged files retain a null file_id, so their
-- history is keyed by storage_path instead.
CREATE UNIQUE INDEX uq_file_integrity_findings_active_file
  ON private.file_integrity_findings(file_id)
  WHERE status IN ('open', 'quarantined', 'restoring') AND file_id IS NOT NULL;

CREATE UNIQUE INDEX uq_file_integrity_findings_active_path
  ON private.file_integrity_findings(storage_path)
  WHERE status IN ('open', 'quarantined', 'restoring') AND file_id IS NULL;

CREATE TRIGGER file_integrity_findings_set_updated_at
  BEFORE UPDATE ON private.file_integrity_findings
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE POLICY "file_integrity_findings_select" ON private.file_integrity_findings
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'security.view'));

GRANT SELECT ON private.file_integrity_findings TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_integrity_findings TO service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Backup blob checks (R2 snapshot comparison)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE TABLE private.file_integrity_backup_checks (
  check_id       uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  finding_id     uuid        NOT NULL REFERENCES private.file_integrity_findings(finding_id) ON DELETE CASCADE,
  file_id        uuid,
  backup_folder  text        NOT NULL CHECK (backup_folder ~ '^\d{4}-\d{2}-\d{2}$'),
  storage_path   text        NOT NULL CHECK (char_length(storage_path) BETWEEN 1 AND 500),
  expected_hash  text        NOT NULL CHECK (expected_hash ~ '^[0-9a-f]{64}$'),
  actual_hash    text        CHECK (actual_hash IS NULL OR actual_hash ~ '^[0-9a-f]{64}$'),
  matches_expected boolean,
  error_message  text,
  checked_at     timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.file_integrity_backup_checks ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_file_integrity_backup_checks_finding
  ON private.file_integrity_backup_checks(finding_id, checked_at DESC);

CREATE POLICY "file_integrity_backup_checks_select" ON private.file_integrity_backup_checks
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'security.view'));

GRANT SELECT ON private.file_integrity_backup_checks TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.file_integrity_backup_checks TO service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. API views (security_invoker — RLS on private tables always applies)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE VIEW api.file_integrity_findings
  WITH (security_invoker = on) AS
  SELECT finding_id, file_id, application_id, file_name, storage_path, version,
         kind, expected_hash, actual_hash, first_detected_at, last_detected_at,
         detection_count, latest_scan_id, status, resolution, resolution_note,
         restore_backup_folder, resolved_by, resolved_at, quarantined_at,
         quarantined_by, quarantine_reason, created_at, updated_at
  FROM private.file_integrity_findings;

GRANT SELECT ON api.file_integrity_findings TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON api.file_integrity_findings TO service_role;

CREATE VIEW api.file_integrity_backup_checks
  WITH (security_invoker = on) AS
  SELECT check_id, finding_id, file_id, backup_folder, storage_path,
         expected_hash, actual_hash, matches_expected, error_message, checked_at
  FROM private.file_integrity_backup_checks;

GRANT SELECT ON api.file_integrity_backup_checks TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON api.file_integrity_backup_checks TO service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. Quarantine helper — used by storage policies and the revision RPC
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.is_file_quarantined(p_file_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.file_integrity_findings
    WHERE file_id = p_file_id
      AND status IN ('quarantined', 'restoring')
  );
$$;

REVOKE ALL ON FUNCTION private.is_file_quarantined(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_file_quarantined(uuid) TO authenticated, service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 6. Read surface
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.list_file_integrity_findings_impl()
RETURNS TABLE (
  finding_id            uuid,
  file_id               uuid,
  application_id        uuid,
  file_name             text,
  storage_path          text,
  version               integer,
  kind                  text,
  expected_hash         text,
  actual_hash           text,
  first_detected_at     timestamptz,
  last_detected_at      timestamptz,
  detection_count       integer,
  status                text,
  resolution            text,
  resolution_note       text,
  restore_backup_folder text,
  resolved_by           uuid,
  resolved_by_name      text,
  resolved_at           timestamptz,
  quarantined_at        timestamptz,
  quarantined_by        uuid,
  quarantined_by_name   text,
  quarantine_reason     text,
  created_at            timestamptz,
  updated_at            timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'security.view') THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    f.finding_id,
    f.file_id,
    f.application_id,
    f.file_name,
    f.storage_path,
    f.version,
    f.kind,
    f.expected_hash,
    f.actual_hash,
    f.first_detected_at,
    f.last_detected_at,
    f.detection_count,
    f.status,
    f.resolution,
    f.resolution_note,
    f.restore_backup_folder,
    f.resolved_by,
    COALESCE(
      NULLIF(concat_ws(' ', ru.first_name, ru.middle_name, ru.last_name), ''),
      'Unknown'
    ) AS resolved_by_name,
    f.resolved_at,
    f.quarantined_at,
    f.quarantined_by,
    COALESCE(
      NULLIF(concat_ws(' ', qu.first_name, qu.middle_name, qu.last_name), ''),
      'Unknown'
    ) AS quarantined_by_name,
    f.quarantine_reason,
    f.created_at,
    f.updated_at
  FROM private.file_integrity_findings f
  LEFT JOIN private.user_profiles ru ON ru.user_id = f.resolved_by
  LEFT JOIN private.user_profiles qu ON qu.user_id = f.quarantined_by
  WHERE f.status IN ('open', 'quarantined', 'restoring')
  ORDER BY
    CASE f.status
      WHEN 'restoring' THEN 0
      WHEN 'quarantined' THEN 1
      ELSE 2
    END,
    f.last_detected_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION private.list_file_integrity_findings_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_file_integrity_findings_impl() TO authenticated;

CREATE FUNCTION api.list_file_integrity_findings()
RETURNS TABLE (
  finding_id            uuid,
  file_id               uuid,
  application_id        uuid,
  file_name             text,
  storage_path          text,
  version               integer,
  kind                  text,
  expected_hash         text,
  actual_hash           text,
  first_detected_at     timestamptz,
  last_detected_at      timestamptz,
  detection_count       integer,
  status                text,
  resolution            text,
  resolution_note       text,
  restore_backup_folder text,
  resolved_by           uuid,
  resolved_by_name      text,
  resolved_at           timestamptz,
  quarantined_at        timestamptz,
  quarantined_by        uuid,
  quarantined_by_name   text,
  quarantine_reason     text,
  created_at            timestamptz,
  updated_at            timestamptz
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_file_integrity_findings_impl();
$$;

REVOKE ALL ON FUNCTION api.list_file_integrity_findings() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_file_integrity_findings() TO authenticated;

-- The vault only needs file ids to render a "Quarantined" badge; this does
-- not expose finding hashes to users who cannot access the Security page.
CREATE FUNCTION private.list_quarantined_file_ids_impl()
RETURNS TABLE (file_id uuid)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'files.view') THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT DISTINCT f.file_id
  FROM private.file_integrity_findings f
  WHERE f.status IN ('quarantined', 'restoring')
    AND f.file_id IS NOT NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.list_quarantined_file_ids_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_quarantined_file_ids_impl() TO authenticated;

CREATE FUNCTION api.list_quarantined_file_ids()
RETURNS TABLE (file_id uuid)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_quarantined_file_ids_impl();
$$;

REVOKE ALL ON FUNCTION api.list_quarantined_file_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_quarantined_file_ids() TO authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- 7. Write paths
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.quarantine_file_finding_impl(
  p_finding_id uuid,
  p_reason text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor       uuid := (SELECT auth.uid());
  v_reason      text := left(
    COALESCE(NULLIF(btrim(p_reason), ''), 'Quarantined from security investigation'),
    500
  );
  v_status      text;
  v_file_name   text;
  v_version     integer;
  v_expected    text;
  v_actual      text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.file_quarantine') THEN
    RAISE EXCEPTION 'Access denied: missing security.file_quarantine permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_finding_id IS NULL THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  SELECT status, file_name, version, expected_hash, actual_hash
    INTO v_status, v_file_name, v_version, v_expected, v_actual
    FROM private.file_integrity_findings
   WHERE finding_id = p_finding_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_status <> 'open' THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  UPDATE private.file_integrity_findings
  SET status = 'quarantined',
      quarantined_at = now(),
      quarantined_by = v_actor,
      quarantine_reason = v_reason,
      updated_at = now()
  WHERE finding_id = p_finding_id
    AND status = 'open';

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', 'open');
  END IF;

  INSERT INTO private.audit_logs (
    actor_id, details, severity_level, ip_address, event_type, changes
  )
  VALUES (
    v_actor,
    format('Quarantined file "%s" (v%s) after an integrity finding: %s', v_file_name, v_version, v_reason),
    'warning',
    p_actor_ip,
    'Quarantined File',
    jsonb_build_object(
      'status', jsonb_build_object('old', v_status, 'new', 'quarantined'),
      'expected_hash', jsonb_build_object('old', NULL, 'new', v_expected),
      'actual_hash', jsonb_build_object('old', NULL, 'new', v_actual),
      'reason', jsonb_build_object('old', NULL, 'new', v_reason)
    )
  );

  RETURN jsonb_build_object('status', 'ok', 'finding_status', 'quarantined');
END;
$$;

REVOKE ALL ON FUNCTION private.quarantine_file_finding_impl(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.quarantine_file_finding_impl(uuid, text, inet) TO authenticated;

CREATE FUNCTION api.quarantine_file_finding(
  p_finding_id uuid,
  p_reason text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.quarantine_file_finding_impl(p_finding_id, p_reason, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.quarantine_file_finding(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.quarantine_file_finding(uuid, text, inet) TO authenticated;

CREATE FUNCTION private.release_file_quarantine_impl(
  p_finding_id uuid,
  p_note text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor     uuid := (SELECT auth.uid());
  v_note      text := left(COALESCE(NULLIF(btrim(p_note), ''), 'Released after security investigation'), 1000);
  v_status    text;
  v_file_name text;
  v_version   integer;
  v_reason    text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.file_quarantine') THEN
    RAISE EXCEPTION 'Access denied: missing security.file_quarantine permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_finding_id IS NULL THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  SELECT status, file_name, version, quarantine_reason
    INTO v_status, v_file_name, v_version, v_reason
    FROM private.file_integrity_findings
   WHERE finding_id = p_finding_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_status <> 'quarantined' THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  UPDATE private.file_integrity_findings
  SET status = 'open',
      resolution = NULL,
      resolution_note = v_note,
      restore_backup_folder = NULL,
      resolved_by = NULL,
      resolved_at = NULL,
      quarantined_at = NULL,
      quarantined_by = NULL,
      quarantine_reason = NULL,
      updated_at = now()
  WHERE finding_id = p_finding_id
    AND status = 'quarantined';

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', 'quarantined');
  END IF;

  INSERT INTO private.audit_logs (
    actor_id, details, severity_level, ip_address, event_type, changes
  )
  VALUES (
    v_actor,
    format('Released file "%s" (v%s) from quarantine: %s', v_file_name, v_version, v_note),
    'notice',
    p_actor_ip,
    'Released File From Quarantine',
    jsonb_build_object(
      'status', jsonb_build_object('old', 'quarantined', 'new', 'open'),
      'reason', jsonb_build_object('old', v_reason, 'new', NULL),
      'note', jsonb_build_object('old', NULL, 'new', v_note)
    )
  );

  RETURN jsonb_build_object('status', 'ok', 'finding_status', 'open');
END;
$$;

REVOKE ALL ON FUNCTION private.release_file_quarantine_impl(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.release_file_quarantine_impl(uuid, text, inet) TO authenticated;

CREATE FUNCTION api.release_file_quarantine(
  p_finding_id uuid,
  p_note text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.release_file_quarantine_impl(p_finding_id, p_note, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.release_file_quarantine(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.release_file_quarantine(uuid, text, inet) TO authenticated;

CREATE FUNCTION private.dismiss_file_finding_impl(
  p_finding_id uuid,
  p_note text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor     uuid := (SELECT auth.uid());
  v_note      text := btrim(COALESCE(p_note, ''));
  v_status    text;
  v_file_name text;
  v_version   integer;
  v_expected  text;
  v_actual    text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.file_resolve') THEN
    RAISE EXCEPTION 'Access denied: missing security.file_resolve permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_finding_id IS NULL THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF char_length(v_note) < 10 THEN
    RETURN jsonb_build_object('status', 'invalid_note');
  END IF;

  SELECT status, file_name, version, expected_hash, actual_hash
    INTO v_status, v_file_name, v_version, v_expected, v_actual
    FROM private.file_integrity_findings
   WHERE finding_id = p_finding_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_status NOT IN ('open', 'quarantined') THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  UPDATE private.file_integrity_findings
  SET status = 'dismissed',
      resolution = 'dismissed',
      resolution_note = v_note,
      restore_backup_folder = NULL,
      resolved_by = v_actor,
      resolved_at = now(),
      quarantined_at = NULL,
      quarantined_by = NULL,
      quarantine_reason = NULL,
      updated_at = now()
  WHERE finding_id = p_finding_id
    AND status IN ('open', 'quarantined');

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  INSERT INTO private.audit_logs (
    actor_id, details, severity_level, ip_address, event_type, changes
  )
  VALUES (
    v_actor,
    format('Dismissed the integrity finding for "%s" (v%s): %s', v_file_name, v_version, v_note),
    'warning',
    p_actor_ip,
    'Dismissed File Integrity Finding',
    jsonb_build_object(
      'status', jsonb_build_object('old', v_status, 'new', 'dismissed'),
      'expected_hash', jsonb_build_object('old', v_expected, 'new', NULL),
      'actual_hash', jsonb_build_object('old', v_actual, 'new', NULL),
      'note', jsonb_build_object('old', NULL, 'new', v_note)
    )
  );

  RETURN jsonb_build_object('status', 'ok', 'finding_status', 'dismissed');
END;
$$;

REVOKE ALL ON FUNCTION private.dismiss_file_finding_impl(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.dismiss_file_finding_impl(uuid, text, inet) TO authenticated;

CREATE FUNCTION api.dismiss_file_finding(
  p_finding_id uuid,
  p_note text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.dismiss_file_finding_impl(p_finding_id, p_note, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.dismiss_file_finding(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.dismiss_file_finding(uuid, text, inet) TO authenticated;

CREATE FUNCTION private.mark_finding_restoring_impl(
  p_finding_id uuid,
  p_backup_folder text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor       uuid := (SELECT auth.uid());
  v_folder      text := btrim(COALESCE(p_backup_folder, ''));
  v_status      text;
  v_file_id     uuid;
  v_file_name   text;
  v_version     integer;
  v_storage_path text;
  v_expected    text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.file_restore') THEN
    RAISE EXCEPTION 'Access denied: missing security.file_restore permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_finding_id IS NULL THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_folder !~ '^\d{4}-\d{2}-\d{2}$' THEN
    RETURN jsonb_build_object('status', 'invalid_folder');
  END IF;

  SELECT status, file_id, file_name, version, storage_path, expected_hash
    INTO v_status, v_file_id, v_file_name, v_version, v_storage_path, v_expected
    FROM private.file_integrity_findings
   WHERE finding_id = p_finding_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_status NOT IN ('open', 'quarantined') THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  IF v_file_id IS NULL OR v_storage_path IS NULL OR v_expected IS NULL THEN
    RETURN jsonb_build_object('status', 'missing_baseline');
  END IF;

  UPDATE private.file_integrity_findings
  SET status = 'restoring',
      restore_backup_folder = v_folder,
      resolution = NULL,
      resolution_note = format('Restore requested from snapshot %s', v_folder),
      resolved_by = NULL,
      resolved_at = NULL,
      quarantined_at = COALESCE(quarantined_at, now()),
      quarantined_by = COALESCE(quarantined_by, v_actor),
      quarantine_reason = COALESCE(quarantine_reason, 'Restore in progress'),
      updated_at = now()
  WHERE finding_id = p_finding_id
    AND status IN ('open', 'quarantined');

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  INSERT INTO private.audit_logs (
    actor_id, details, severity_level, ip_address, event_type, changes
  )
  VALUES (
    v_actor,
    format('Requested a backup restore of "%s" (v%s) from snapshot %s', v_file_name, v_version, v_folder),
    'warning',
    p_actor_ip,
    'Requested File Restore From Backup',
    jsonb_build_object(
      'status', jsonb_build_object('old', v_status, 'new', 'restoring'),
      'backup_folder', jsonb_build_object('old', NULL, 'new', v_folder),
      'expected_hash', jsonb_build_object('old', NULL, 'new', v_expected)
    )
  );

  RETURN jsonb_build_object(
    'status', 'ok',
    'finding_status', 'restoring',
    'file_id', v_file_id,
    'file_name', v_file_name,
    'version', v_version,
    'storage_path', v_storage_path,
    'expected_hash', v_expected
  );
END;
$$;

REVOKE ALL ON FUNCTION private.mark_finding_restoring_impl(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.mark_finding_restoring_impl(uuid, text, inet) TO authenticated;

CREATE FUNCTION api.mark_finding_restoring(
  p_finding_id uuid,
  p_backup_folder text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.mark_finding_restoring_impl(p_finding_id, p_backup_folder, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.mark_finding_restoring(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.mark_finding_restoring(uuid, text, inet) TO authenticated;

CREATE FUNCTION private.revert_finding_restore_impl(
  p_finding_id uuid,
  p_error text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor  uuid := (SELECT auth.uid());
  v_error  text := left(COALESCE(NULLIF(btrim(p_error), ''), 'Restore dispatch failed'), 1000);
  v_status text;
  v_name   text;
  v_version integer;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.file_restore') THEN
    RAISE EXCEPTION 'Access denied: missing security.file_restore permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  SELECT status, file_name, version
    INTO v_status, v_name, v_version
    FROM private.file_integrity_findings
   WHERE finding_id = p_finding_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_status <> 'restoring' THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', v_status);
  END IF;

  UPDATE private.file_integrity_findings
  SET status = 'quarantined',
      resolution_note = v_error,
      updated_at = now()
  WHERE finding_id = p_finding_id
    AND status = 'restoring';

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid_state', 'current_status', 'restoring');
  END IF;

  INSERT INTO private.audit_logs (
    actor_id, details, severity_level, ip_address, event_type, changes
  )
  VALUES (
    v_actor,
    format('Restore dispatch failed for "%s" (v%s): %s', v_name, v_version, v_error),
    'warning',
    p_actor_ip,
    'File Restore Failed',
    jsonb_build_object('status', jsonb_build_object('old', 'restoring', 'new', 'quarantined'))
  );

  RETURN jsonb_build_object('status', 'ok', 'finding_status', 'quarantined');
END;
$$;

REVOKE ALL ON FUNCTION private.revert_finding_restore_impl(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.revert_finding_restore_impl(uuid, text, inet) TO authenticated;

CREATE FUNCTION api.revert_finding_restore(
  p_finding_id uuid,
  p_error text,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.revert_finding_restore_impl(p_finding_id, p_error, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.revert_finding_restore(uuid, text, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.revert_finding_restore(uuid, text, inet) TO authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- 8. Enforcement: storage reads/writes + revision RPC + ledger appends
-- ─────────────────────────────────────────────────────────────────────────────

DROP POLICY IF EXISTS "application_files_select" ON storage.objects;

CREATE POLICY "application_files_select" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'application-files'
    AND name ~ '^[0-9a-f-]{36}/[0-9]+$'
    AND private.has_permission((SELECT auth.uid()), 'files.download')
    AND private.can_access_file((string_to_array(name, '/'))[1]::uuid, (SELECT auth.uid()))
    AND NOT private.is_file_quarantined((string_to_array(name, '/'))[1]::uuid)
  );

DROP POLICY IF EXISTS "application_files_insert" ON storage.objects;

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
    AND NOT private.is_file_quarantined((string_to_array(name, '/'))[1]::uuid)
  );

DROP POLICY IF EXISTS "file_ledger_insert" ON private.file_ledger;

CREATE POLICY "file_ledger_insert" ON private.file_ledger
  FOR INSERT TO authenticated
  WITH CHECK (
    (
      private.has_permission((SELECT auth.uid()), 'files.upload')
      OR private.has_permission((SELECT auth.uid()), 'files.revision')
    )
    AND private.can_write_file(file_id, (SELECT auth.uid()))
    AND uploader_id = (SELECT auth.uid())
    AND NOT private.is_file_quarantined(file_id)
  );

-- Recreate the revision RPC with an explicit quarantine guard. The storage
-- policy already blocks the blob upload; this protects the metadata + ledger
-- path as well (and applies to any direct PostgREST call).
CREATE OR REPLACE FUNCTION api.register_file_revision(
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
  IF private.is_file_quarantined(p_file_id) THEN
    RAISE EXCEPTION 'File is quarantined and cannot accept revisions';
  END IF;

  UPDATE private.file_metadata
  SET size = p_size,
      storage_path = p_storage_path,
      original_hash = p_original_hash,
      encrypted_hash = p_encrypted_hash,
      file_nonce = p_file_nonce,
      current_version = current_version + 1
  WHERE file_id = p_file_id;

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

-- ─────────────────────────────────────────────────────────────────────────────
-- 9. Backfill active findings from the latest completed scan per file
-- ─────────────────────────────────────────────────────────────────────────────

WITH latest AS (
  SELECT DISTINCT ON (COALESCE(r.file_id::text, r.storage_path))
    r.result_id,
    r.file_id,
    r.file_name,
    r.storage_path,
    r.version,
    r.status AS result_status,
    r.expected_hash,
    r.actual_hash,
    r.created_at,
    r.scan_id,
    fm.application_id
  FROM private.file_integrity_scan_results r
  JOIN private.file_integrity_scans s ON s.scan_id = r.scan_id
  LEFT JOIN private.file_metadata fm ON fm.file_id = r.file_id
  WHERE s.status = 'completed'
  ORDER BY COALESCE(r.file_id::text, r.storage_path), s.started_at DESC, r.created_at DESC
)
INSERT INTO private.file_integrity_findings (
  file_id, application_id, file_name, storage_path, version, kind,
  expected_hash, actual_hash, first_detected_at, last_detected_at,
  detection_count, latest_scan_id, status
)
SELECT
  latest.file_id,
  latest.application_id,
  latest.file_name,
  latest.storage_path,
  latest.version,
  latest.result_status,
  latest.expected_hash,
  latest.actual_hash,
  latest.created_at,
  latest.created_at,
  1,
  latest.scan_id,
  'open'
FROM latest
WHERE latest.result_status IN ('mismatch', 'missing', 'error')
  AND NOT EXISTS (
    SELECT 1
    FROM private.file_integrity_findings f
    WHERE f.storage_path = latest.storage_path
      AND f.status IN ('open', 'quarantined', 'restoring')
  );
