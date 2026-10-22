-- Migration: archived accounts lose access at the data layer.
--
-- `private.user_profiles.is_active = false` is the archive flag. Until now it
-- only filtered the `api.user_profiles` view; `private.has_permission()` - the
-- gate used by almost every RLS policy - ignored it. An archived user holding
-- a still-valid access token could therefore read/write through PostgREST and
-- Storage until that token expired, even though the app-side login/session
-- check rejects them. The GoTrue ban applied on archive blocks sign-in and
-- refresh, but it does not revoke an already-issued access token either.
--
-- This migration makes the flag authoritative for RBAC:
--   1. has_permission: inactive/missing profile => false. The System Admin
--      bypass now comes after the active check.
--   2. get_my_permissions_impl: inactive => '{}'.
--   3. current_user_role(): inactive => NULL, so the role-based clauses in
--      ip_applications and file_dek cannot match.
--   4. application_files_delete also requires an active profile, so an
--      archived uploader cannot delete their blobs with a stale token.
--
-- `api.get_my_profile()` intentionally keeps returning the caller's own row
-- (including is_active): hooks.server.ts needs it to detect and evict an
-- archived session.
--
-- All three functions keep SECURITY DEFINER where they already had it and pin
-- `search_path = ''` (fully qualified bodies), following the two-tier advisor
-- rule. Existing grants are re-asserted below.

-- ─── 1. RBAC gate ───────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.has_permission(p_user_id uuid, p_permission_key text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_role text;
  v_is_active boolean;
BEGIN
  SELECT role, is_active
    INTO v_role, v_is_active
    FROM private.user_profiles
   WHERE user_id = p_user_id;

  -- No profile, or an archived profile: no permissions at all. This must
  -- precede the System Admin bypass, otherwise an archived System Admin keeps
  -- every permission.
  IF v_role IS NULL OR v_is_active IS NOT TRUE THEN
    RETURN false;
  END IF;

  IF v_role = 'System Admin' THEN
    RETURN true;
  END IF;

  IF EXISTS (
    SELECT 1
      FROM private.user_permissions up
      JOIN private.permissions p ON p.permission_id = up.permission_id
     WHERE up.user_id = p_user_id
       AND p.key = p_permission_key
  ) THEN
    RETURN true;
  END IF;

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

REVOKE ALL ON FUNCTION private.has_permission(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_permission(uuid, text) TO authenticated;

-- ─── 2. Permission list for the admin layout ────────────────────────────────

CREATE OR REPLACE FUNCTION private.get_my_permissions_impl()
RETURNS text[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_role text;
  v_is_active boolean;
  v_keys text[];
BEGIN
  SELECT role, is_active
    INTO v_role, v_is_active
    FROM private.user_profiles
   WHERE user_id = (SELECT auth.uid());

  IF v_role IS NULL OR v_is_active IS NOT TRUE THEN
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

REVOKE ALL ON FUNCTION private.get_my_permissions_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_my_permissions_impl() TO authenticated;

-- ─── 3. Role helper used by the policies ───────────────────────────────────

CREATE OR REPLACE FUNCTION private.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT role
    FROM private.user_profiles
   WHERE user_id = (SELECT auth.uid())
     AND is_active;
$$;

REVOKE ALL ON FUNCTION private.current_user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.current_user_role() TO authenticated;

-- ─── 4. Storage rollback deletes require an active account ─────────────────

DROP POLICY IF EXISTS "application_files_delete" ON storage.objects;

CREATE POLICY "application_files_delete" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'application-files'
    AND owner_id = (SELECT auth.uid())::text
    AND EXISTS (
      SELECT 1
        FROM private.user_profiles up
       WHERE up.user_id = (SELECT auth.uid())
         AND up.is_active
    )
  );
