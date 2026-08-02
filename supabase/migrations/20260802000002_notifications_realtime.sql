-- Migration: Real-time notification delivery.
--
-- Architecture: AFTER INSERT trigger on private.notifications → realtime.send()
-- on a PRIVATE per-user channel (user:<id>:notifications). Clients subscribe
-- with { private: true }; Realtime Authorization (RLS on realtime.messages)
-- ensures a user can only ever join their own topic. Clients receive NO publish
-- permission — only the SECURITY DEFINER trigger function can broadcast, so
-- forged cross-user notifications are impossible.
--
-- Also fixes a silent gap: api.notifications granted SELECT only, so the
-- best-effort fan-out in /new-filing (and any future caller) could not insert
-- through the view.

-- ─── 1. View grants (DML through the security_invoker view) ─────────────────
-- RLS on private.notifications remains the enforcement layer:
--   insert → actor/self/applications.edit, update/delete → own rows only.

GRANT INSERT, UPDATE, DELETE ON api.notifications TO authenticated;
GRANT INSERT, UPDATE, DELETE ON api.notifications TO service_role;

-- ─── 2. Broadcast trigger ────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.broadcast_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send(
    jsonb_build_object(
      'id',         NEW.id,
      'user_id',    NEW.user_id,
      'actor_id',   NEW.actor_id,
      'title',      NEW.title,
      'message',    NEW.message,
      'link',       NEW.link,
      'is_read',    NEW.is_read,
      'created_at', NEW.created_at
    ),
    'new_notification',                              -- event
    'user:' || NEW.user_id::text || ':notifications', -- topic (per-user)
    true                                             -- private channel
  );
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_notification() FROM PUBLIC;

CREATE TRIGGER notifications_broadcast
  AFTER INSERT ON private.notifications
  FOR EACH ROW EXECUTE FUNCTION private.broadcast_notification();

-- ─── 3. Realtime Authorization (RLS on realtime.messages) ───────────────────
-- Join = a SELECT probe against realtime.messages for the requested topic.
-- Users may only join their own notification topic. No INSERT policy is
-- created: clients can never publish, only the trigger (table owner) sends.

CREATE POLICY "notifications_receive_own" ON realtime.messages
FOR SELECT TO authenticated
USING (
  realtime.messages.extension = 'broadcast'
  AND (SELECT realtime.topic()) = 'user:' || (SELECT auth.uid())::text || ':notifications'
);
