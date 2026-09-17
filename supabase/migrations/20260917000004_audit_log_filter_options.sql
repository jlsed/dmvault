-- Migration: audit-log filter option sources.
--
-- The /audit-logs filter panel needs two vocabularies only the trail itself
-- can answer:
--   1. the event categories present in the trail (with frequency counts), and
--   2. the actors present in the trail (for the Actor picker).
--
-- Neither is served from `api.list_users`: that directory is gated on
-- `users.view`, so an audit-only role could not call it, and handing the full
-- staff list to anyone holding `audit_logs.view` would be a directory leak.
-- These read `private.audit_logs` (+ `private.user_profiles` for names) and
-- are themselves gated on `audit_logs.view`.
--
-- Two-tier pattern (private SECURITY DEFINER impl + api SECURITY INVOKER
-- wrapper) keeps Supabase Security Advisor lint 0029 at zero: the impl lives
-- in `private`, which is not exposed to the Data API. RLS is bypassed inside
-- the DEFINER impl, hence the explicit `has_permission()` guard.
--
-- Note: Root is intentionally NOT excluded from the actor list. Root's
-- actions are the one deliberate, visible trace in the audit trail
-- (see memory-bank/rootAccount.md, D5/D7).

-- ─── api.list_audit_event_types() ────────────────────────────────────────────

CREATE FUNCTION private.list_audit_event_types_impl()
RETURNS TABLE (
  event_type  text,
  event_count bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT l.event_type, count(*) AS event_count
  FROM private.audit_logs l
  WHERE private.has_permission((SELECT auth.uid()), 'audit_logs.view')
  GROUP BY l.event_type
  ORDER BY event_count DESC, l.event_type ASC;
$$;

REVOKE ALL ON FUNCTION private.list_audit_event_types_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_audit_event_types_impl() TO authenticated;

CREATE FUNCTION api.list_audit_event_types()
RETURNS TABLE (
  event_type  text,
  event_count bigint
)
LANGUAGE sql
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT * FROM private.list_audit_event_types_impl();
$$;

REVOKE ALL ON FUNCTION api.list_audit_event_types() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_audit_event_types() TO authenticated;

-- ─── api.list_audit_actors() ─────────────────────────────────────────────────

CREATE FUNCTION private.list_audit_actors_impl()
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
         trim(
           COALESCE(LEFT(up.first_name, 1) || '. ', '') ||
           COALESCE(LEFT(up.middle_name, 1) || '. ', '') ||
           COALESCE(up.last_name, '')
         ) AS full_name
  FROM private.audit_logs l
  JOIN private.user_profiles up ON up.user_id = l.actor_id
  WHERE l.actor_id IS NOT NULL
    AND private.has_permission((SELECT auth.uid()), 'audit_logs.view')
  ORDER BY full_name ASC;
$$;

REVOKE ALL ON FUNCTION private.list_audit_actors_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_audit_actors_impl() TO authenticated;

CREATE FUNCTION api.list_audit_actors()
RETURNS TABLE (
  actor_id  uuid,
  full_name text
)
LANGUAGE sql
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT * FROM private.list_audit_actors_impl();
$$;

REVOKE ALL ON FUNCTION api.list_audit_actors() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_audit_actors() TO authenticated;
