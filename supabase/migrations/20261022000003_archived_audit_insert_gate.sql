-- Migration: archived accounts cannot append audit entries.
--
-- `audit_logs_insert` is the one write policy in the audit trail and it only
-- checks `actor_id = auth.uid()`. An archived user holding an unexpired access
-- token could therefore forge entries attributed to themselves until the token
-- expired, even though the app-side guard and the permission gate reject every
-- other read/write. Require an active profile as well.
--
-- Service-role inserts (cron, GoTrue-driven login lockout, Root bootstrap and
-- the pre-auth injection audit) bypass RLS and are unaffected. The policy stays
-- append-only: there are still no UPDATE/DELETE policies.

DROP POLICY IF EXISTS "audit_logs_insert" ON private.audit_logs;

CREATE POLICY "audit_logs_insert" ON private.audit_logs
  FOR INSERT TO authenticated
  WITH CHECK (
    actor_id = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1
        FROM private.user_profiles up
       WHERE up.user_id = (SELECT auth.uid())
         AND up.is_active
    )
  );
