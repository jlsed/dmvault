-- Migration: Account Settings module — active-session listing + own-rows audit read.
--
-- 1. `api.list_my_sessions()` — two-tier RPC exposing the caller's OWN
--    auth.sessions rows (user-agent, IP, AAL, activity timestamps) for the
--    /account/settings Active Sessions & Device Management card. The `auth`
--    schema is not exposed to the Data API, so a SECURITY DEFINER impl is
--    required. It is strictly caller-scoped (`user_id = auth.uid()`), which is
--    the documented lint-0029 exception class (same as api.get_my_profile /
--    api.get_my_permissions — hardened, returns only the caller's own rows).
-- 2. `audit_logs_select_own` RLS policy — every authenticated user may read
--    their OWN audit trail (actor_id = auth.uid()) through the existing
--    security_invoker `api.audit_logs` view. Powers the personal security
--    activity log on /account/settings. The permission-gated
--    `audit_logs_select` policy is unchanged; both are permissive policies,
--    so privileged readers keep full visibility while users gain self-only
--    transparency.

-- ─── 1. Active sessions RPC (two-tier) ──────────────────────────────────────

CREATE OR REPLACE FUNCTION private.list_my_sessions_impl()
RETURNS TABLE (
  session_id uuid,
  created_at timestamptz,
  last_active_at timestamptz,
  user_agent text,
  ip text,
  aal text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- Caller-scoped by construction: no permission gate required — a user may
  -- always inspect their own sessions. auth.uid() is NULL for anon, which
  -- makes the predicate match zero rows.
  RETURN QUERY
  SELECT
    s.id,
    s.created_at,
    s.updated_at,
    s.user_agent,
    host(s.ip),
    s.aal::text
  FROM auth.sessions s
  WHERE s.user_id = (SELECT auth.uid())
    AND (s.not_after IS NULL OR s.not_after > now())
  ORDER BY s.updated_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION private.list_my_sessions_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_my_sessions_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.list_my_sessions()
RETURNS TABLE (
  session_id uuid,
  created_at timestamptz,
  last_active_at timestamptz,
  user_agent text,
  ip text,
  aal text
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_my_sessions_impl();
$$;

REVOKE ALL ON FUNCTION api.list_my_sessions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_my_sessions() TO authenticated;

-- ─── 2. Own-rows audit read policy ──────────────────────────────────────────

CREATE POLICY audit_logs_select_own ON private.audit_logs
FOR SELECT TO authenticated
USING (actor_id = (SELECT auth.uid()));
