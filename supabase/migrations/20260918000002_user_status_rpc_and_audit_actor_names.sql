-- Migration: user status write path + audit actor display names.
-- Applied 2026-09-18
--
-- Two defects surfaced by the first live Root session. Both trace back to the
-- same architectural trap: `api.user_profiles` is a security-invoker view whose
-- definition filters `WHERE is_active = true`.
--
-- 1. Restoring an archived account silently did nothing. The `/users` and
--    `/users/[id]` `setUserStatus` actions wrote `is_active` through that view.
--    An automatically-updatable view only ever updates rows VISIBLE through it
--    (the view's WHERE clause filters the UPDATE, exactly as it filters a
--    SELECT). Archiving worked because the target was still active — and so
--    visible — at write time; restoring targeted a row the view does not
--    expose, so the UPDATE matched zero rows. PostgREST reports an empty result
--    as success (not an error), so the action wrote a `Restored Account` audit
--    entry and returned `{ success: true }` while the account stayed archived.
--    Fix: a dedicated DEFINER RPC that writes `private.user_profiles` directly
--    and returns the affected-row count, so the app can tell a real change from
--    a silent no-op.
--
-- 2. The `/audit-logs` Actor column rendered "Unknown"/"System" for real
--    actors. The table's `user_profiles(first_name, last_name, role)` embed
--    resolves through the same view, so archived actors lost their profile row
--    (the audit trail still references them) and the Root row carries NULL
--    names. `api.list_audit_actors` reads `private.user_profiles` directly (no
--    is_active filter), so it is extended here to return a real display name —
--    full name, else the auth email — for every actor in the trail.
--
-- Pattern: private.<fn>_impl() SECURITY DEFINER (explicit has_permission guard,
-- pinned search_path) + api.<fn>() SECURITY INVOKER wrapper. Advisor lint 0029
-- stays at zero because the impl lives in the unexposed `private` schema.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. api.set_user_status() — archive/restore that can reach archived rows
-- ═════════════════════════════════════════════════════════════════════════════

-- Returns the number of rows actually changed (0 = target vanished, or the
-- value already matched). The BEFORE UPDATE trigger `guard_user_governance`
-- still fires and remains the real enforcement layer for System Admin immunity
-- (D9/I10) and Root immutability — this RPC only bypasses the *view* filter,
-- never a policy or trigger.
CREATE FUNCTION private.set_user_status_impl(p_user_id uuid, p_is_active boolean)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_rows integer;
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'users.archive') THEN
    RAISE EXCEPTION 'Access denied: missing users.archive permission';
  END IF;

  UPDATE private.user_profiles
     SET is_active = p_is_active
   WHERE user_id = p_user_id;

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION private.set_user_status_impl(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.set_user_status_impl(uuid, boolean) TO authenticated;

CREATE FUNCTION api.set_user_status(p_user_id uuid, p_is_active boolean)
RETURNS integer
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.set_user_status_impl(p_user_id, p_is_active);
$$;

REVOKE ALL ON FUNCTION api.set_user_status(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.set_user_status(uuid, boolean) TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. api.list_audit_actors() — a real display name for every trail actor
-- ══════════════════════════════════════════════════════════════════════════════

-- `full_name` is now the full display name (was initials) and falls back to the
-- auth email when the profile has no name — which is exactly the Root row
-- bootstrapped by RC-4. `CREATE OR REPLACE` keeps the existing grants; the
-- `api.list_audit_actors()` INVOKER wrapper is unchanged because the return
-- type is identical.
CREATE OR REPLACE FUNCTION private.list_audit_actors_impl()
RETURNS TABLE (
  actor_id  uuid,
  full_name text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT DISTINCT
         l.actor_id,
         COALESCE(
           NULLIF(concat_ws(' ', up.first_name, up.middle_name, up.last_name), ''),
           au.email::text,
           'Unknown user'
         ) AS full_name
  FROM private.audit_logs l
  JOIN private.user_profiles up ON up.user_id = l.actor_id
  LEFT JOIN auth.users au ON au.id = l.actor_id
  WHERE l.actor_id IS NOT NULL
    AND private.has_permission((SELECT auth.uid()), 'audit_logs.view')
  ORDER BY full_name ASC;
$$;

REVOKE ALL ON FUNCTION private.list_audit_actors_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_audit_actors_impl() TO authenticated;