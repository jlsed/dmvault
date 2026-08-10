-- Migration: Restore cascade file reporting. restore_archived_items reports the
-- files un-archived by the ip_applications_cascade_archive_files trigger
--
-- Gap: restoring an application (directly, or as a client's linked child) flips
-- is_archived → false, which fires the cascade trigger and silently un-archives
-- the application's files. Those files never appeared in the RPC outcome list,
-- so the /archive server action only audit-logged items explicitly present in
-- the restore payload, so cascade-restored files left no "Restored File" trail.
--
-- Fix: pass 2 (applications) snapshots each app's archived files BEFORE the
-- UPDATE; when the UPDATE actually flips the row (firing the trigger), the
-- snapshot files are appended to the outcome list as restored file rows. Each
-- cascade row carries its file_name in a `name` field so the audit trail stays
-- complete even when the actor cannot read the file row through RLS afterward
-- (e.g. restoring another team's application with only applications.archive).
-- Pass 3 skips payload files already reported via the cascade (no duplicates).

CREATE OR REPLACE FUNCTION private.restore_archived_items_impl(p_items jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_item jsonb;
  v_kind text;
  v_id uuid;
  v_results jsonb := '[]'::jsonb;
  v_parent_archived boolean;
  v_currently_archived boolean;
  v_updated integer;
  v_archived_files jsonb;
  v_cascade_file_ids jsonb := '[]'::jsonb;
  v_file jsonb;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL THEN
    RAISE EXCEPTION 'Access denied: not authenticated';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Invalid payload: expected a JSON array';
  END IF;

  -- ── Pass 1: clients ───────────────────────────────────────────────────────
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_kind := v_item->>'kind';
    IF v_kind <> 'client' THEN CONTINUE; END IF;
    v_id := (v_item->>'id')::uuid;

    IF NOT private.has_permission(v_caller_id, 'clients.archive') THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'no_permission');
      CONTINUE;
    END IF;

    UPDATE private.client_profiles
    SET is_archived = false, archived_at = NULL
    WHERE client_id = v_id AND is_archived = true;
    GET DIAGNOSTICS v_updated = ROW_COUNT;

    IF v_updated = 0 AND EXISTS (
      SELECT 1 FROM private.client_profiles c
      WHERE c.client_id = v_id AND c.is_archived = false
    ) THEN
      -- Already active (e.g. duplicate payload entry), treat as restored.
      v_updated := 1;
    END IF;

    v_results := v_results || jsonb_build_object(
      'kind', v_kind, 'id', v_id,
      'restored', v_updated > 0,
      'reason', CASE WHEN v_updated > 0 THEN NULL ELSE 'not_found' END);
  END LOOP;

  -- ── Pass 2: applications (parent client must be active by now) ────────────
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_kind := v_item->>'kind';
    IF v_kind <> 'application' THEN CONTINUE; END IF;
    v_id := (v_item->>'id')::uuid;

    IF NOT private.has_permission(v_caller_id, 'applications.archive') THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'no_permission');
      CONTINUE;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM private.ip_applications a
                   WHERE a.application_id = v_id) THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'not_found');
      CONTINUE;
    END IF;

    SELECT EXISTS (
      SELECT 1 FROM private.ip_applications a
      JOIN private.client_profiles c ON c.client_id = a.client_id
      WHERE a.application_id = v_id AND c.is_archived = true
    ) INTO v_parent_archived;

    IF v_parent_archived THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'parent_archived');
      CONTINUE;
    END IF;

    -- Snapshot the app's archived files BEFORE the update, because afterwards the
    -- cascade trigger has already flipped them to is_archived = false.
    SELECT coalesce(
      jsonb_agg(jsonb_build_object('id', f.file_id, 'name', f.file_name)),
      '[]'::jsonb
    )
    INTO v_archived_files
    FROM private.file_metadata f
    WHERE f.application_id = v_id AND f.is_archived = true;

    UPDATE private.ip_applications
    SET is_archived = false, archived_at = NULL
    WHERE application_id = v_id AND is_archived = true;
    -- cascade_archive_application_files trigger un-archives this app's files
    GET DIAGNOSTICS v_updated = ROW_COUNT;

    v_results := v_results || jsonb_build_object(
      'kind', v_kind, 'id', v_id, 'restored', true, 'reason', NULL);

    -- The trigger just un-archived the snapshot files: report each as a
    -- restored file outcome so the caller writes one audit entry per file.
    IF v_updated > 0 THEN
      FOR v_file IN SELECT * FROM jsonb_array_elements(v_archived_files) LOOP
        v_cascade_file_ids := v_cascade_file_ids || to_jsonb(v_file->>'id');
        v_results := v_results || jsonb_build_object(
          'kind', 'file',
          'id', (v_file->>'id')::uuid,
          'restored', true,
          'reason', NULL,
          'name', v_file->>'name');
      END LOOP;
    END IF;
  END LOOP;

  -- ── Pass 3: files (parent application must be active by now) ──────────────
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_kind := v_item->>'kind';
    IF v_kind <> 'file' THEN CONTINUE; END IF;
    v_id := (v_item->>'id')::uuid;

    IF v_cascade_file_ids ? v_id::text THEN
      -- Already reported as restored via the application cascade in pass 2.
      CONTINUE;
    END IF;

    IF NOT private.has_permission(v_caller_id, 'files.archive') THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'no_permission');
      CONTINUE;
    END IF;

    SELECT f.is_archived INTO v_currently_archived
    FROM private.file_metadata f
    WHERE f.file_id = v_id;

    IF v_currently_archived IS NULL THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'not_found');
      CONTINUE;
    END IF;

    IF v_currently_archived = false THEN
      -- Already active (e.g. restored by an earlier payload entry's cascade).
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', true, 'reason', NULL);
      CONTINUE;
    END IF;

    SELECT EXISTS (
      SELECT 1 FROM private.file_metadata f
      JOIN private.ip_applications a ON a.application_id = f.application_id
      WHERE f.file_id = v_id AND a.is_archived = true
    ) INTO v_parent_archived;

    IF v_parent_archived THEN
      v_results := v_results || jsonb_build_object(
        'kind', v_kind, 'id', v_id, 'restored', false, 'reason', 'parent_archived');
      CONTINUE;
    END IF;

    UPDATE private.file_metadata
    SET is_archived = false, archived_at = NULL
    WHERE file_id = v_id AND is_archived = true;

    v_results := v_results || jsonb_build_object(
      'kind', v_kind, 'id', v_id, 'restored', true, 'reason', NULL);
  END LOOP;

  RETURN v_results;
END;
$$;

REVOKE ALL ON FUNCTION private.restore_archived_items_impl(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.restore_archived_items_impl(jsonb) TO authenticated;
