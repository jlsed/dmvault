-- Migration: admin profile-write RPC (same view-filter trap as set_user_status).
-- Applied 2026-09-18
--
-- The `saveUser` action on /users/[id] wrote every editable profile field through
-- `api.user_profiles`, whose definition ends `WHERE is_active = true`:
--
--   CREATE VIEW api.user_profiles WITH (security_invoker = on) AS
--     SELECT ... FROM private.user_profiles WHERE is_active = true;
--
-- An automatically-updatable view only ever updates rows VISIBLE through it, so
-- the view's WHERE clause filters an UPDATE exactly as it filters a SELECT. The
-- `setUserStatus` actions already hit this (restore silently matched zero rows and
-- PostgREST reported that as success — fixed by 20260918000002). The profile edit
-- path had the identical defect and was left in place at the time:
--
--   * a `users.edit` holder editing an ARCHIVED account loaded the profile fine
--     (`private.get_user_profile_detail_impl` reads `private.user_profiles`
--     directly, no is_active filter) but the UPDATE matched zero rows;
--   * PostgREST reports an empty result as success, not an error, so `saveUser`
--     wrote an `Edited Account` audit entry and returned `{ success: true }` while
--     the profile was unchanged — including flipping an archived account back to
--     Active through the form's Account Status select.
--
-- Fix: a purpose-built RPC that writes `private.user_profiles` directly and returns
-- the affected-row count, so the action can fail loudly on a no-op. `saveUser`
-- already requires `users.edit` (verifyPermission), so the impl re-asserts that
-- same permission as its own second line of defence.
--
-- `guard_user_governance` (RC-1) still fires on the UPDATE and remains the
-- enforcement layer for System-Admin immunity (D9/I10) and Root immutability, and
-- `set_updated_at` still stamps `updated_at` — the RPC bypasses only the *view*
-- filter, never a policy or trigger.
--
-- Pattern: private.<fn>_impl() SECURITY DEFINER (explicit has_permission guard,
-- pinned search_path) + api.<fn>() SECURITY INVOKER wrapper. Advisor lint 0029
-- stays at zero because the impl lives in the unexposed `private` schema.

-- ══════════════════════════════════════════════════════════════════════════════
-- api.update_user_profile() — profile edits that can reach archived rows
-- ══════════════════════════════════════════════════════════════════════════════

-- Returns the number of rows actually changed (0 = target vanished between the
-- action's read and write). Fields mirror the strict `UpdateUserSchema` payload
-- exactly; `email` is deliberately absent (it is owned by GoTrue).
CREATE FUNCTION private.update_user_profile_impl(
  p_user_id        uuid,
  p_first_name     text,
  p_middle_name    text,
  p_last_name      text,
  p_role           text,
  p_contact_number text,
  p_address        text,
  p_is_active      boolean
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_rows integer;
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'users.edit') THEN
    RAISE EXCEPTION 'Access denied: missing users.edit permission';
  END IF;

  UPDATE private.user_profiles
     SET first_name     = p_first_name,
         middle_name    = p_middle_name,
         last_name      = p_last_name,
         role           = p_role,
         contact_number = p_contact_number,
         address        = p_address,
         is_active      = p_is_active
   WHERE user_id = p_user_id;

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION private.update_user_profile_impl(uuid, text, text, text, text, text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.update_user_profile_impl(uuid, text, text, text, text, text, text, boolean) TO authenticated;

CREATE FUNCTION api.update_user_profile(
  p_user_id        uuid,
  p_first_name     text,
  p_middle_name    text,
  p_last_name      text,
  p_role           text,
  p_contact_number text,
  p_address        text,
  p_is_active      boolean
)
RETURNS integer
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.update_user_profile_impl(
    p_user_id,
    p_first_name,
    p_middle_name,
    p_last_name,
    p_role,
    p_contact_number,
    p_address,
    p_is_active
  );
$$;

REVOKE ALL ON FUNCTION api.update_user_profile(uuid, text, text, text, text, text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.update_user_profile(uuid, text, text, text, text, text, text, boolean) TO authenticated;
