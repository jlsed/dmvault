-- Migration: has_permission() helper + RLS policies for all login-module tables
-- Zero USING(true) — every policy has an ownership or permission predicate.

-- ─── Permission Check Helper ────────────────────────────────────────────────
-- Checks user_permissions (direct grant) first, then role_permissions via
-- user_profiles.role. System Admin bypasses all checks (matches old behavior).

CREATE FUNCTION private.has_permission(p_user_id uuid, p_permission_key text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_role text;
BEGIN
  -- Get user's role
  SELECT role INTO v_role
  FROM private.user_profiles
  WHERE user_id = p_user_id;

  -- No profile → no permissions
  IF v_role IS NULL THEN
    RETURN false;
  END IF;

  -- System Admin has all permissions (cannot be restricted)
  IF v_role = 'System Admin' THEN
    RETURN true;
  END IF;

  -- Check direct user permission grant
  IF EXISTS (
    SELECT 1
    FROM private.user_permissions up
    JOIN private.permissions p ON p.permission_id = up.permission_id
    WHERE up.user_id = p_user_id
      AND p.key = p_permission_key
  ) THEN
    RETURN true;
  END IF;

  -- Check role-based permission
  IF EXISTS (
    SELECT 1
    FROM private.role_permissions rp
    JOIN private.permissions p ON p.permission_id = rp.permission_id
    WHERE rp.role = v_role
      AND p.key = p_permission_key
  ) THEN
    RETURN true;
  END IF;

  RETURN false;
END;
$$;

REVOKE ALL ON FUNCTION private.has_permission FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.has_permission TO authenticated;

-- ─── roles policies ─────────────────────────────────────────────────────────

CREATE POLICY "roles_select" ON private.roles
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "roles_insert" ON private.roles
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "roles_update" ON private.roles
  FOR UPDATE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'))
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

-- ─── permissions policies ───────────────────────────────────────────────────

CREATE POLICY "permissions_select" ON private.permissions
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "permissions_insert" ON private.permissions
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "permissions_update" ON private.permissions
  FOR UPDATE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'))
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

-- ─── role_permissions policies ──────────────────────────────────────────────

CREATE POLICY "role_permissions_select" ON private.role_permissions
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "role_permissions_insert" ON private.role_permissions
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "role_permissions_update" ON private.role_permissions
  FOR UPDATE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'))
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "role_permissions_delete" ON private.role_permissions
  FOR DELETE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

-- ─── user_permissions policies ──────────────────────────────────────────────

-- Users can see their own direct grants; admins see all
CREATE POLICY "user_permissions_select" ON private.user_permissions
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR private.has_permission((SELECT auth.uid()), 'permissions.manage')
  );

CREATE POLICY "user_permissions_insert" ON private.user_permissions
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

CREATE POLICY "user_permissions_delete" ON private.user_permissions
  FOR DELETE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'permissions.manage'));

-- ─── user_profiles policies ─────────────────────────────────────────────────

-- Users can read their own profile; users.view grants read access to all
CREATE POLICY "user_profiles_select" ON private.user_profiles
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR private.has_permission((SELECT auth.uid()), 'users.view')
  );

CREATE POLICY "user_profiles_insert" ON private.user_profiles
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'users.create'));

-- Users can update their own profile; users.edit grants update access to all
CREATE POLICY "user_profiles_update" ON private.user_profiles
  FOR UPDATE TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR private.has_permission((SELECT auth.uid()), 'users.edit')
  )
  WITH CHECK (
    user_id = (SELECT auth.uid())
    OR private.has_permission((SELECT auth.uid()), 'users.edit')
  );

-- ─── user_secret policies ───────────────────────────────────────────────────
-- Strictly own-row access. No permission override — encryption keys are personal.

CREATE POLICY "user_secret_select" ON private.user_secret
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

CREATE POLICY "user_secret_insert" ON private.user_secret
  FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "user_secret_update" ON private.user_secret
  FOR UPDATE TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

-- ─── audit_logs policies ────────────────────────────────────────────────────

CREATE POLICY "audit_logs_select" ON private.audit_logs
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'audit_logs.view'));

-- Users can only insert audit entries as themselves
CREATE POLICY "audit_logs_insert" ON private.audit_logs
  FOR INSERT TO authenticated
  WITH CHECK (actor_id = (SELECT auth.uid()));

-- No UPDATE or DELETE policies — audit log is append-only
