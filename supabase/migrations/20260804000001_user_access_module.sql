-- Migration: User access module — per-user permission overrides page backend.
--
-- 1. api.get_user_access(p_user_id) — two-tier lint-0029 RPC for the Edit
--    Access page: target profile + auth email + onboarding flag + the target's
--    direct user_permissions overrides, in one guarded call.
--    Why SECURITY DEFINER impl is unavoidable: the email column requires
--    reading auth.users, which DMVault never exposes through views.
--    Guard: permissions.manage (same gate as the page and every RBAC table's
--    RLS policies — a caller without it receives an empty result).
--
-- 2. roles_delete RLS policy + api.roles DELETE grant — enables deleting
--    CUSTOM roles from the Edit Access page. The system-role guard lives IN
--    the policy (is_system = false) so even direct Data API abuse cannot
--    delete system roles. FK ON DELETE RESTRICT on user_profiles.role remains
--    the backstop for in-use roles; role_permissions cascades.

-- ─── api.get_user_access(p_user_id) ──────────────────────────────────────────
-- Single-row jsonb payload:
--   { user_id, role, first_name, middle_name, last_name, is_active,
--     created_at, email, has_secret, override_ids: uuid[] }
-- Returns no rows when the caller lacks permissions.manage OR the target does
-- not exist (caller can't distinguish — no existence leak).

CREATE FUNCTION private.get_user_access_impl(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'permissions.manage') THEN
    RETURN NULL;
  END IF;

  SELECT jsonb_build_object(
           'user_id',      up.user_id,
           'role',         up.role,
           'first_name',   up.first_name,
           'middle_name',  up.middle_name,
           'last_name',    up.last_name,
           'is_active',    up.is_active,
           'created_at',   up.created_at,
           'email',        au.email,
           'has_secret',   (us.recovery_confirmed_at IS NOT NULL),
           'override_ids', COALESCE(
                             (SELECT jsonb_agg(uperm.permission_id)
                              FROM private.user_permissions uperm
                              WHERE uperm.user_id = up.user_id),
                             '[]'::jsonb
                           )
         )
    INTO v_result
  FROM private.user_profiles up
  JOIN auth.users au ON au.id = up.user_id
  LEFT JOIN private.user_secret us ON us.user_id = up.user_id
  WHERE up.user_id = p_user_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION private.get_user_access_impl(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_user_access_impl(uuid) TO authenticated;

CREATE FUNCTION api.get_user_access(p_user_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_user_access_impl(p_user_id);
$$;

REVOKE ALL ON FUNCTION api.get_user_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_user_access(uuid) TO authenticated, service_role;

-- ─── roles DELETE (custom roles only) ────────────────────────────────────────

CREATE POLICY "roles_delete" ON private.roles
  FOR DELETE TO authenticated
  USING (
    is_system = false
    AND private.has_permission((SELECT auth.uid()), 'permissions.manage')
  );

GRANT DELETE ON api.roles TO authenticated, service_role;
