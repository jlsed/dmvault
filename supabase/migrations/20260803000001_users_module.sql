-- Migration: Users module — list users (with email + onboarding status) and
-- roles-with-permissions for the invite form's role picker.
--
-- Why SECURITY DEFINER impls are unavoidable here:
--   * list_users must read auth.users for the Email column — DMVault never
--     exposes auth.users through views, so a guarded DEFINER function in the
--     private schema is the only sanctioned path.
--   * list_roles_with_permissions reads private.roles / role_permissions /
--     permissions whose RLS requires `permissions.manage`; inviting a user
--     only requires `users.create`, so the guard is relaxed deliberately.
-- Pattern: private.<fn>_impl() SECURITY DEFINER (internal has_permission
-- guard, pinned search_path) + api.<fn>() SECURITY INVOKER wrapper — keeps
-- Supabase Security Advisor lint 0029 at zero.

-- ─── api.list_users() ────────────────────────────────────────────────────────
-- Full staff directory for the user management table, including archived
-- accounts (the api.user_profiles view filters is_active = true, so the
-- archive badge would otherwise be impossible) and each user's email.
-- has_secret mirrors DMVault onboarding truth: the key bootstrap is complete
-- (recovery_confirmed_at set), equivalent to filechain's has_secret flag.

CREATE FUNCTION private.list_users_impl()
RETURNS TABLE (
  user_id        uuid,
  role           text,
  first_name     text,
  middle_name    text,
  last_name      text,
  is_active      boolean,
  contact_number text,
  address        text,
  created_at     timestamptz,
  email          text,
  has_secret     boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'users.view') THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    up.user_id,
    up.role,
    up.first_name,
    up.middle_name,
    up.last_name,
    up.is_active,
    up.contact_number,
    up.address,
    up.created_at,
    au.email::text,
    (us.recovery_confirmed_at IS NOT NULL) AS has_secret
  FROM private.user_profiles up
  JOIN auth.users au ON au.id = up.user_id
  LEFT JOIN private.user_secret us ON us.user_id = up.user_id
  ORDER BY up.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION private.list_users_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_users_impl() TO authenticated;

CREATE FUNCTION api.list_users()
RETURNS TABLE (
  user_id        uuid,
  role           text,
  first_name     text,
  middle_name    text,
  last_name      text,
  is_active      boolean,
  contact_number text,
  address        text,
  created_at     timestamptz,
  email          text,
  has_secret     boolean
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_users_impl();
$$;

REVOKE ALL ON FUNCTION api.list_users() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_users() TO authenticated, service_role;

-- ─── api.list_roles_with_permissions() ───────────────────────────────────────
-- Every role with its preset permissions (key/label/category, ordered by
-- sort_order). Drives the invite form's role cards: description + explicit
-- permission badges so admins see what each role can access before granting.

CREATE FUNCTION private.list_roles_with_permissions_impl()
RETURNS TABLE (
  name        text,
  description text,
  is_system   boolean,
  permissions jsonb
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'users.create') THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    r.name,
    r.description,
    r.is_system,
    COALESCE(
      (
        SELECT jsonb_agg(
                 jsonb_build_object(
                   'key',      p.key,
                   'label',    p.label,
                   'category', p.category
                 )
                 ORDER BY p.sort_order
               )
        FROM private.role_permissions rp
        JOIN private.permissions p ON p.permission_id = rp.permission_id
        WHERE rp.role = r.name
      ),
      '[]'::jsonb
    ) AS permissions
  FROM private.roles r
  ORDER BY r.name;
END;
$$;

REVOKE ALL ON FUNCTION private.list_roles_with_permissions_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_roles_with_permissions_impl() TO authenticated;

CREATE FUNCTION api.list_roles_with_permissions()
RETURNS TABLE (
  name        text,
  description text,
  is_system   boolean,
  permissions jsonb
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_roles_with_permissions_impl();
$$;

REVOKE ALL ON FUNCTION api.list_roles_with_permissions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_roles_with_permissions() TO authenticated, service_role;
