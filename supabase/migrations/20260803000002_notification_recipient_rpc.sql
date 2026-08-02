-- Migration: RLS-safe recipient resolution for notification fan-out.
--
-- Bug: assignment notifications silently never reached anyone. The fan-out in
-- /new-filing (and now application team reassignment) resolves recipients via
-- `fetchUserIdsByRoles()`, which selects from the api.user_profiles view with
-- the CALLER'S session. The user_profiles_select RLS policy only allows
-- seeing your own row unless you hold users.view — and the roles that submit
-- filings (Application Officer) or edit applications (Patent/TM/Copyright
-- Team) do not hold it. The recipient list therefore collapsed to zero rows
-- and insertNotificationBatch() early-returned: no rows, no broadcasts.
--
-- Fix: resolve recipients inside a SECURITY DEFINER function instead. It
-- bypasses the row-level gate but returns ONLY bare user_ids (no names,
-- emails, or other PII), and is itself permission-gated to callers who can
-- legitimately trigger a fan-out (forms.submit / applications.edit — System
-- Admin passes via the has_permission short-circuit).
--
-- Follows the established two-layer pattern (advisor lint 0029):
--   private.<fn>_impl() — SECURITY DEFINER, not REST-exposed
--   api.<fn>()          — SECURITY INVOKER thin wrapper, granted to authenticated

CREATE OR REPLACE FUNCTION private.get_user_ids_by_roles_impl(
  p_roles text[],
  p_exclude uuid DEFAULT NULL
)
RETURNS uuid[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
BEGIN
  -- Only actors who can trigger a notification fan-out may resolve recipients.
  IF NOT (
    private.has_permission((SELECT auth.uid()), 'forms.submit')
    OR private.has_permission((SELECT auth.uid()), 'applications.edit')
  ) THEN
    RETURN '{}';
  END IF;

  IF p_roles IS NULL OR cardinality(p_roles) = 0 THEN
    RETURN '{}';
  END IF;

  RETURN (
    SELECT coalesce(array_agg(up.user_id ORDER BY up.user_id), '{}')
    FROM private.user_profiles up
    WHERE up.role = ANY (p_roles)
      AND up.is_active = true
      AND up.user_id IS DISTINCT FROM p_exclude
  );
END;
$$;

GRANT EXECUTE ON FUNCTION private.get_user_ids_by_roles_impl(text[], uuid) TO authenticated;

CREATE OR REPLACE FUNCTION api.get_user_ids_by_roles(
  p_roles text[],
  p_exclude uuid DEFAULT NULL
)
RETURNS uuid[]
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT private.get_user_ids_by_roles_impl(p_roles, p_exclude);
$$;

REVOKE ALL ON FUNCTION api.get_user_ids_by_roles(text[], uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_user_ids_by_roles(text[], uuid) TO authenticated;
