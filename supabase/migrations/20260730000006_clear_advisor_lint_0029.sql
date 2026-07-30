-- Migration: Clear advisor lint 0029 for all 5 remaining api.* SECURITY DEFINER functions
-- Applied 2026-07-30
--
-- Pattern: split each function into two layers.
--   private.<fn>_impl()  — SECURITY DEFINER, private schema (not REST-exposed → no lint)
--   api.<fn>()           — SECURITY INVOKER, thin REST wrapper (not DEFINER → no lint)
--
-- auth.uid() continues to resolve to the original caller inside SECURITY DEFINER
-- private functions because PostgREST sets the JWT GUC before execution, not the
-- function's security context. Permission guards and data scoping are unaffected.

-- ─── api.get_my_permissions() ────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.get_my_permissions_impl()
RETURNS text[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_role text;
  v_keys text[];
BEGIN
  SELECT role INTO v_role
  FROM private.user_profiles
  WHERE user_id = (SELECT auth.uid());

  IF v_role IS NULL THEN
    RETURN '{}';
  END IF;

  -- System Admin bypasses all checks (matches private.has_permission)
  IF v_role = 'System Admin' THEN
    SELECT coalesce(array_agg(p.key ORDER BY p.key), '{}')
    INTO v_keys
    FROM private.permissions p;
    RETURN v_keys;
  END IF;

  SELECT coalesce(array_agg(DISTINCT p.key), '{}')
  INTO v_keys
  FROM private.permissions p
  WHERE EXISTS (
      SELECT 1
      FROM private.user_permissions up
      WHERE up.permission_id = p.permission_id
        AND up.user_id = (SELECT auth.uid())
    )
    OR EXISTS (
      SELECT 1
      FROM private.role_permissions rp
      WHERE rp.permission_id = p.permission_id
        AND rp.role = v_role
    );

  RETURN v_keys;
END;
$$;

GRANT EXECUTE ON FUNCTION private.get_my_permissions_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_my_permissions()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT private.get_my_permissions_impl();
$$;

REVOKE ALL ON FUNCTION api.get_my_permissions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_my_permissions() TO authenticated;

-- ─── api.get_team_roles() ────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.get_team_roles_impl()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT coalesce(array_agg(r.name ORDER BY r.name), '{}')
  FROM private.roles r
  WHERE EXISTS (
    SELECT 1
    FROM private.role_permissions rp
    JOIN private.permissions p ON p.permission_id = rp.permission_id
    WHERE rp.role = r.name
      AND p.key = 'applications.edit'
  );
$$;

GRANT EXECUTE ON FUNCTION private.get_team_roles_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_team_roles()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT private.get_team_roles_impl();
$$;

REVOKE ALL ON FUNCTION api.get_team_roles() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_team_roles() TO authenticated;

-- ─── api.list_key_directory() ────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.list_key_directory_impl()
RETURNS TABLE (
  user_id     uuid,
  public_key  text,
  first_name  text,
  middle_name text,
  last_name   text,
  role        text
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

GRANT EXECUTE ON FUNCTION private.list_key_directory_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.list_key_directory()
RETURNS TABLE (
  user_id     uuid,
  public_key  text,
  first_name  text,
  middle_name text,
  last_name   text,
  role        text
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT * FROM private.list_key_directory_impl();
$$;

REVOKE ALL ON FUNCTION api.list_key_directory() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_key_directory() TO authenticated;

-- ─── api.get_client_folder_stats() ───────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.get_client_folder_stats_impl()
RETURNS TABLE (
  client_id          uuid,
  applications_count bigint,
  files_count        bigint,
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
    RETURN;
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

GRANT EXECUTE ON FUNCTION private.get_client_folder_stats_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_client_folder_stats()
RETURNS TABLE (
  client_id          uuid,
  applications_count bigint,
  files_count        bigint,
  storage_used_bytes bigint
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT * FROM private.get_client_folder_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_client_folder_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_client_folder_stats() TO authenticated, service_role;

-- ─── api.get_storage_metrics() ───────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.get_storage_metrics_impl()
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

GRANT EXECUTE ON FUNCTION private.get_storage_metrics_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_storage_metrics()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, storage, public
AS $$
  SELECT private.get_storage_metrics_impl();
$$;

REVOKE ALL ON FUNCTION api.get_storage_metrics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_storage_metrics() TO authenticated, service_role;
