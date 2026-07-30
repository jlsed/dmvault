-- Migration: Harden SECURITY DEFINER stats functions (fix advisor lint 0029)
-- Applied 2026-07-30
--
-- get_client_folder_stats() and get_storage_metrics() were SECURITY DEFINER
-- with EXECUTE granted to `authenticated` but no internal permission check,
-- meaning any signed-in user could call them regardless of role.
--
-- Fix: add a private.has_permission() guard inside each function body.
-- The EXECUTE grant and SECURITY DEFINER are intentionally kept — the
-- elevation is required to bypass RLS on private.file_metadata and
-- private.client_profiles. The guard enforces the business-level gate.
--
-- Note: the Supabase advisor lint 0029 will still fire (it checks grants,
-- not function bodies), but the real-world risk is fully mitigated.

-- ─── api.get_client_folder_stats() ──────────────────────────────────────────
-- Callers must hold clients.view, files.view, OR dashboard.view.
-- Returns an empty result set (not an error) on permission failure to avoid
-- leaking whether the table has data.

CREATE OR REPLACE FUNCTION api.get_client_folder_stats()
RETURNS TABLE (
  client_id uuid,
  applications_count bigint,
  files_count bigint,
  storage_used_bytes bigint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
BEGIN
  IF NOT (
    private.has_permission((SELECT auth.uid()), 'clients.view')
    OR private.has_permission((SELECT auth.uid()), 'files.view')
    OR private.has_permission((SELECT auth.uid()), 'dashboard.view')
  ) THEN
    RETURN; -- empty result set, no error
  END IF;

  RETURN QUERY
  SELECT
    c.client_id,
    COUNT(DISTINCT a.application_id)::bigint AS applications_count,
    COUNT(f.file_id)::bigint                 AS files_count,
    COALESCE(SUM(f.size), 0)::bigint         AS storage_used_bytes
  FROM private.client_profiles c
  LEFT JOIN private.ip_applications a
         ON a.client_id = c.client_id AND a.is_archived = false
  LEFT JOIN private.file_metadata f
         ON f.application_id = a.application_id AND f.is_archived = false
  WHERE c.is_archived = false
  GROUP BY c.client_id;
END;
$$;

-- Grants unchanged — EXECUTE is intentional (guarded internally now).
REVOKE ALL ON FUNCTION api.get_client_folder_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_client_folder_stats() TO authenticated, service_role;

-- ─── api.get_storage_metrics() ───────────────────────────────────────────────
-- Callers must hold dashboard.view OR files.view (shown on both pages).
-- Returns zeroed metrics (not an error) on permission failure.

CREATE OR REPLACE FUNCTION api.get_storage_metrics()
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, storage, public
AS $$
BEGIN
  IF NOT (
    private.has_permission((SELECT auth.uid()), 'dashboard.view')
    OR private.has_permission((SELECT auth.uid()), 'files.view')
  ) THEN
    RETURN json_build_object('storage_size_bytes', 0, 'total_files_count', 0);
  END IF;

  RETURN (
    SELECT json_build_object(
      'storage_size_bytes', COALESCE(SUM(size), 0),
      'total_files_count',  COUNT(*)
    )
    FROM private.file_metadata
    WHERE is_archived = false
  );
END;
$$;

-- Grants unchanged.
REVOKE ALL ON FUNCTION api.get_storage_metrics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_storage_metrics() TO authenticated, service_role;
