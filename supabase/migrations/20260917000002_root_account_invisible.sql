-- Migration: Root account invisibility — hide Root on read paths.
--
-- Delivers RC-2 (D7). Two read paths are made Root-invisible so no staff
-- member ever sees the Root authority as a directory row or a profile page:
--
--   1. `private.list_users_impl` — the `/users` directory RPC now drops the
--      Root row, so `api.list_users` (and everything built on it: the /users
--      table, global search) never lists Root. The NOT EXISTS filter is part
--      of the query itself (not RLS), so it applies to EVERY caller —
--      service_role included — matching D7's "directory RPC itself never
--      returns Root".
--
--   2. `private.get_user_profile_detail_impl` — the profile detail RPC now
--      returns NULL when the target is Root unless the caller IS Root
--      (auth.uid() = target). The existing "target missing -> NULL" + the
--      /users/[id] layout "no target -> 404" path then bounce a direct URL to
--      Root's profile for everyone else, with no existence leak either way.
--
-- Root still works as an ordinary System Admin everywhere else (key
-- directory, timeline assignee picker, team/task assignment). D7 hides Root
-- from the GOVERNANCE directory (/users) and its profile surface, NOT from
-- the operational pickers Root must stay in to receive shares/assignments.
--
-- Grants are preserved: `CREATE OR REPLACE FUNCTION` keeps the existing
-- REVOKE/GRANT from 20260803000001 / 20260804000002.

-- ─── 1. Root excluded from the /users directory RPC ─────────────────────────

CREATE OR REPLACE FUNCTION private.list_users_impl()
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
  WHERE NOT EXISTS (
    SELECT 1 FROM private.root_accounts ra WHERE ra.user_id = up.user_id
  )
  ORDER BY up.created_at DESC;
END;
$$;

-- ─── 2. Root hidden from the profile detail RPC (D7) ─────────────────────────

CREATE OR REPLACE FUNCTION private.get_user_profile_detail_impl(p_user_id uuid)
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

  -- Invisible Root (D7): deny Root's profile to everyone except Root itself.
  -- service_role carries no auth.uid(), so it is denied too — no directory
  -- RPC ever reveals Root. Returning NULL matches the "not found" shape.
  IF EXISTS (SELECT 1 FROM private.root_accounts ra WHERE ra.user_id = p_user_id) THEN
    IF (SELECT auth.uid()) IS DISTINCT FROM p_user_id THEN
      RETURN NULL;
    END IF;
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
