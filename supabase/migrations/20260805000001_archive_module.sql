-- Migration: Archive module — archived-item views, list/restore RPCs, archive.purge seed
-- Powers the /archive hub page:
--   1. api.archived_* views (security_invoker) — hard-delete surface, service_role only
--   2. api.list_archived_items() — two-tier aggregate RPC with relational context
--      (file → application → client names, linked archived id sets for cascade offers)
--   3. api.restore_archived_items(p_items) — two-tier batch restore RPC, topological
--      order (clients → applications → files) with per-item skip reasons
--   4. archive.purge permission seed (System Admin only) — gates permanent deletion
--
-- Security notes:
--   * Authenticated users get NO grants on the archived views — listing goes through
--     the permission-filtered RPC; restores go through the guarded restore RPC;
--     hard deletes are performed by the server-side service client only (cron purge
--     and the archive.purge-gated manual action).
--   * No DELETE for authenticated anywhere: removal stays is_archived-driven.
--
-- Restore cascade semantics:
--   * Restoring an application flips is_archived → false, which fires the existing
--     ip_applications_cascade_archive_files trigger — its archived files come back
--     automatically. The restore RPC reports those as restored (idempotent).
--   * Restoring a client does NOT cascade to its applications (no such trigger);
--     the UI offers the linked archived applications as an explicit opt-in.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. ARCHIVED VIEWS (service_role-only hard-delete/read surface)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.archived_client_profiles
WITH (security_invoker = on) AS
SELECT client_id, is_individual, first_name, middle_name, last_name, email,
       company_name, is_archived, archived_at
FROM private.client_profiles
WHERE is_archived = true;

CREATE VIEW api.archived_ip_applications
WITH (security_invoker = on) AS
SELECT application_id, application_number, title_of_invention, status,
       client_id, is_archived, archived_at
FROM private.ip_applications
WHERE is_archived = true;

CREATE VIEW api.archived_file_metadata
WITH (security_invoker = on) AS
SELECT file_id, file_name, application_id, size, category, storage_path,
       is_archived, archived_at
FROM private.file_metadata
WHERE is_archived = true;

-- service_role only: the cron purge endpoint and the archive.purge-gated manual
-- action both run through the server-side service client. Authenticated users
-- never read or delete through these views directly.
GRANT SELECT, DELETE ON api.archived_client_profiles TO service_role;
GRANT SELECT, DELETE ON api.archived_ip_applications TO service_role;
GRANT SELECT, DELETE ON api.archived_file_metadata TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. api.list_archived_items() — archived rows WITH relational context
--    Categories are filtered by the caller's *.archive permissions.
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.list_archived_items_impl()
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_can_clients boolean;
  v_can_apps boolean;
  v_can_files boolean;
  v_clients json;
  v_applications json;
  v_files json;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL THEN
    RAISE EXCEPTION 'Access denied: not authenticated';
  END IF;

  v_can_clients := private.has_permission(v_caller_id, 'clients.archive');
  v_can_apps := private.has_permission(v_caller_id, 'applications.archive');
  v_can_files := private.has_permission(v_caller_id, 'files.archive');

  IF NOT (v_can_clients OR v_can_apps OR v_can_files) THEN
    RAISE EXCEPTION 'Access denied: missing archive permission';
  END IF;

  -- Archived clients + linked application/file context
  IF v_can_clients THEN
    SELECT coalesce(json_agg(json_build_object(
      'client_id', c.client_id,
      'display_name', coalesce(
        CASE
          WHEN NOT c.is_individual AND nullif(btrim(c.company_name), '') IS NOT NULL
            THEN btrim(c.company_name)
          ELSE nullif(concat_ws(' ', c.first_name, c.last_name), '')
        END,
        'Unknown Client'
      ),
      'is_individual', c.is_individual,
      'email', c.email,
      'archived_at', c.archived_at,
      'archived_application_ids', coalesce(apps.ids, '[]'::json),
      'archived_application_count', coalesce(apps.cnt, 0),
      'active_application_count', coalesce(apps.active_cnt, 0),
      'archived_file_count', coalesce(f.cnt, 0)
    ) ORDER BY c.archived_at DESC), '[]'::json)
    INTO v_clients
    FROM private.client_profiles c
    LEFT JOIN LATERAL (
      SELECT json_agg(a.application_id) FILTER (WHERE a.is_archived = true) AS ids,
             count(*) FILTER (WHERE a.is_archived = true)::integer AS cnt,
             count(*) FILTER (WHERE a.is_archived = false)::integer AS active_cnt
      FROM private.ip_applications a
      WHERE a.client_id = c.client_id
    ) apps ON true
    LEFT JOIN LATERAL (
      SELECT count(*)::integer AS cnt
      FROM private.file_metadata f
      JOIN private.ip_applications a ON a.application_id = f.application_id
      WHERE a.client_id = c.client_id AND f.is_archived = true
    ) f ON true
    WHERE c.is_archived = true;
  ELSE
    v_clients := '[]'::json;
  END IF;

  -- Archived applications + parent client context + linked archived files
  IF v_can_apps THEN
    SELECT coalesce(json_agg(json_build_object(
      'application_id', a.application_id,
      'application_number', a.application_number,
      'title_of_invention', a.title_of_invention,
      'status', a.status,
      'archived_at', a.archived_at,
      'client_id', a.client_id,
      'client_name', coalesce(
        CASE
          WHEN c.client_id IS NULL THEN NULL
          WHEN NOT c.is_individual AND nullif(btrim(c.company_name), '') IS NOT NULL
            THEN btrim(c.company_name)
          ELSE nullif(concat_ws(' ', c.first_name, c.last_name), '')
        END,
        'Unknown Client'
      ),
      'client_is_archived', coalesce(c.is_archived, false),
      'archived_file_ids', coalesce(f.ids, '[]'::json),
      'archived_file_count', coalesce(f.cnt, 0),
      'active_file_count', coalesce(f.active_cnt, 0)
    ) ORDER BY a.archived_at DESC), '[]'::json)
    INTO v_applications
    FROM private.ip_applications a
    LEFT JOIN private.client_profiles c ON c.client_id = a.client_id
    LEFT JOIN LATERAL (
      SELECT json_agg(f.file_id) FILTER (WHERE f.is_archived = true) AS ids,
             count(*) FILTER (WHERE f.is_archived = true)::integer AS cnt,
             count(*) FILTER (WHERE f.is_archived = false)::integer AS active_cnt
      FROM private.file_metadata f
      WHERE f.application_id = a.application_id
    ) f ON true
    WHERE a.is_archived = true;
  ELSE
    v_applications := '[]'::json;
  END IF;

  -- Archived files + parent application/client context
  IF v_can_files THEN
    SELECT coalesce(json_agg(json_build_object(
      'file_id', f.file_id,
      'file_name', f.file_name,
      'category', f.category,
      'size', f.size,
      'archived_at', f.archived_at,
      'application_id', f.application_id,
      'application_title', a.title_of_invention,
      'application_is_archived', coalesce(a.is_archived, false),
      'client_id', a.client_id,
      'client_name', (
        SELECT coalesce(
          CASE
            WHEN NOT c.is_individual AND nullif(btrim(c.company_name), '') IS NOT NULL
              THEN btrim(c.company_name)
            ELSE nullif(concat_ws(' ', c.first_name, c.last_name), '')
          END,
          'Unknown Client'
        )
        FROM private.client_profiles c
        WHERE c.client_id = a.client_id
      )
    ) ORDER BY f.archived_at DESC), '[]'::json)
    INTO v_files
    FROM private.file_metadata f
    LEFT JOIN private.ip_applications a ON a.application_id = f.application_id
    WHERE f.is_archived = true;
  ELSE
    v_files := '[]'::json;
  END IF;

  RETURN json_build_object(
    'clients', v_clients,
    'applications', v_applications,
    'files', v_files
  );
END;
$$;

REVOKE ALL ON FUNCTION private.list_archived_items_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_archived_items_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.list_archived_items()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.list_archived_items_impl();
$$;

REVOKE ALL ON FUNCTION api.list_archived_items() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_archived_items() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. api.restore_archived_items(p_items) — batch restore, topological order
--    p_items: jsonb array of { "kind": "client"|"application"|"file", "id": uuid }
--    Returns jsonb array of { kind, id, restored, reason } where reason is one of
--    NULL (restored) | 'not_found' | 'no_permission' | 'parent_archived'.
--    Idempotent: an item that ends the call active reports restored = true even
--    when the app→files cascade trigger (not its own UPDATE) did the work.
--    The whole call runs as one transaction (function atomicity).
-- ══════════════════════════════════════════════════════════════════════════════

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
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL THEN
    RAISE EXCEPTION 'Access denied: not authenticated';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Invalid payload: expected a JSON array';
  END IF;

  -- ── Pass 1: clients ────────────────────────────────────────────────────────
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
      -- Already active (e.g. duplicate payload entry) — treat as restored.
      v_updated := 1;
    END IF;

    v_results := v_results || jsonb_build_object(
      'kind', v_kind, 'id', v_id,
      'restored', v_updated > 0,
      'reason', CASE WHEN v_updated > 0 THEN NULL ELSE 'not_found' END);
  END LOOP;

  -- ── Pass 2: applications (parent client must be active by now) ─────────────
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

    UPDATE private.ip_applications
    SET is_archived = false, archived_at = NULL
    WHERE application_id = v_id AND is_archived = true;
    -- cascade_archive_application_files trigger un-archives this app's files

    v_results := v_results || jsonb_build_object(
      'kind', v_kind, 'id', v_id, 'restored', true, 'reason', NULL);
  END LOOP;

  -- ── Pass 3: files (parent application must be active by now) ───────────────
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_kind := v_item->>'kind';
    IF v_kind <> 'file' THEN CONTINUE; END IF;
    v_id := (v_item->>'id')::uuid;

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
      -- Already active (typically via the app→files cascade trigger in pass 2).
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

CREATE OR REPLACE FUNCTION api.restore_archived_items(p_items jsonb)
RETURNS jsonb
LANGUAGE sql
VOLATILE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.restore_archived_items_impl(p_items);
$$;

REVOKE ALL ON FUNCTION api.restore_archived_items(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.restore_archived_items(jsonb) TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 4. SEED: archive.purge permission (System Admin only)
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES (
  'archive.purge',
  'Permanently Delete Archived Items',
  'Allows permanent deletion of archived items before the 30-day retention window ends.',
  'Archive',
  1
)
ON CONFLICT (key) DO NOTHING;

INSERT INTO private.role_permissions (role, permission_id)
SELECT r.name, p.permission_id
FROM private.roles r, private.permissions p
WHERE p.key = 'archive.purge'
  AND r.name = 'System Admin'
ON CONFLICT DO NOTHING;
