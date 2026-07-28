-- Migration: api.get_team_roles() — role names that are valid ip_applications
-- assignment targets for the Team Assigned dropdown on the application detail page.
--
-- A role qualifies as a "team" when it holds the applications.edit permission via
-- role_permissions (Patent Team / TM Team / Copyright Team today). New teams seeded
-- with applications.edit appear automatically — no app-code change required.
--
-- SECURITY DEFINER is required: role_permissions / permissions are RLS-gated to
-- permissions.manage, so a plain invoker could not resolve the grant graph.
-- Returns non-sensitive reference data (role names only) to any authenticated user
-- — same trust pattern as api.get_my_permissions().

CREATE FUNCTION api.get_team_roles()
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

REVOKE ALL ON FUNCTION api.get_team_roles() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_team_roles() TO authenticated;
