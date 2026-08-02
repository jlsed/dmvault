-- Migration: User profile detail page (/users/[id]) — single-round-trip RPC
-- returning the target's full profile (with auth email + onboarding flag) and
-- their EFFECTIVE permission set with per-grant provenance.
--
-- Why a new RPC instead of reusing api.get_user_access:
--   * get_user_access is gated by permissions.manage (correct for the Edit
--     Access matrix) and lacks contact_number/address. The profile page is a
--     users.view surface — the same gate as the /users directory and the
--     details sheet — so it needs its own guarded function.
--   * The permission catalog views (roles / permissions / role_permissions)
--     are all RLS-gated by permissions.manage, so a users.view caller cannot
--     assemble the effective set client-side. Computing it here via
--     private.has_permission keeps the catalog locked down while giving the
--     UI truthful capability data.
--
-- Effective-permission semantics (mirrors private.has_permission exactly):
--   source 'system'   — System Admin: every catalog permission is granted.
--   source 'role'     — granted via the user's role preset (role_permissions).
--   source 'override' — granted via a direct user_permissions row. Overrides
--                       are additive-only, so a grant that is BOTH inherited
--                       and explicit is reported as 'role' (the preset alone
--                       would keep it if the override were removed).
--
-- Pattern: private.<fn>_impl() SECURITY DEFINER (internal has_permission
-- guard, pinned search_path) + api.<fn>() SECURITY INVOKER wrapper — keeps
-- Supabase Security Advisor lint 0029 at zero. Returns NULL both when the
-- target does not exist and when the caller lacks users.view (no existence
-- leak).

CREATE FUNCTION private.get_user_profile_detail_impl(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_profile  private.user_profiles%ROWTYPE;
  v_email    text;
  v_has_secret boolean;
  v_is_system_admin boolean;
  v_permissions jsonb;
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'users.view') THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_profile
  FROM private.user_profiles
  WHERE user_id = p_user_id;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT au.email::text INTO v_email
  FROM auth.users au
  WHERE au.id = p_user_id;

  SELECT (us.recovery_confirmed_at IS NOT NULL) INTO v_has_secret
  FROM private.user_secret us
  WHERE us.user_id = p_user_id;

  v_is_system_admin := v_profile.role = 'System Admin';
  v_has_secret := COALESCE(v_has_secret, false);

  WITH effective AS (
    SELECT
      p.key,
      p.label,
      p.category,
      p.sort_order,
      CASE
        WHEN v_is_system_admin THEN 'system'
        WHEN EXISTS (
          SELECT 1 FROM private.role_permissions rp
          WHERE rp.role = v_profile.role AND rp.permission_id = p.permission_id
        ) THEN 'role'
        ELSE 'override'
      END AS source
    FROM private.permissions p
    WHERE v_is_system_admin
       OR private.has_permission(p_user_id, p.key)
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'key', key,
        'label', label,
        'category', category,
        'source', source
      )
      ORDER BY sort_order
    ),
    '[]'::jsonb
  ) INTO v_permissions
  FROM effective;

  RETURN jsonb_build_object(
    'user_id',               v_profile.user_id,
    'role',                  v_profile.role,
    'first_name',            v_profile.first_name,
    'middle_name',           v_profile.middle_name,
    'last_name',             v_profile.last_name,
    'is_active',             v_profile.is_active,
    'contact_number',        v_profile.contact_number,
    'address',               v_profile.address,
    'created_at',            v_profile.created_at,
    'email',                 v_email,
    'has_secret',            v_has_secret,
    'effective_permissions', v_permissions
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_user_profile_detail_impl(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_user_profile_detail_impl(uuid) TO authenticated;

CREATE FUNCTION api.get_user_profile_detail(p_user_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_user_profile_detail_impl(p_user_id);
$$;

REVOKE ALL ON FUNCTION api.get_user_profile_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_user_profile_detail(uuid) TO authenticated, service_role;
