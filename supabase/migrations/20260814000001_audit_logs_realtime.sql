-- Migration: Real-time audit log delivery.
--
-- Architecture: AFTER INSERT trigger on private.audit_logs → realtime.send()
-- on the PRIVATE shared channel (audit-logs). Clients subscribe with
-- { private: true }; Realtime Authorization (RLS on realtime.messages)
-- ensures only users holding the audit_logs.view permission can join the
-- topic. Clients receive NO publish permission, only the SECURITY DEFINER
-- trigger function can broadcast, so forged log events are impossible.
--
-- Unlike notifications (per-user topics), audit logs are permission-scoped:
-- every viewer sees the same stream, so a single shared topic suffices.
--
-- The payload is deliberately slim, because the `changes` diff can be large and
-- realtime broadcast payloads are size-limited, so the page treats the
-- message as a ping and re-fetches rows through its server load.

-- --- 1. Broadcast trigger ----------------------------------------------------

CREATE OR REPLACE FUNCTION private.broadcast_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send(
    jsonb_build_object(
      'log_id',         NEW.log_id,
      'event_type',     NEW.event_type,
      'severity_level', NEW.severity_level,
      'details',        NEW.details,
      'timestamp',      NEW."timestamp"
    ),
    'new_audit_log', -- event
    'audit-logs',    -- topic (shared, permission-gated)
    true             -- private channel
  );
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_audit_log() FROM PUBLIC;

CREATE TRIGGER audit_logs_broadcast
  AFTER INSERT ON private.audit_logs
  FOR EACH ROW EXECUTE FUNCTION private.broadcast_audit_log();

-- --- 2. Realtime Authorization (RLS on realtime.messages) -------------------
-- Join = a SELECT probe against realtime.messages for the requested topic.
-- Only holders of audit_logs.view may join the shared topic, using the same
-- predicate guarding the table itself. No INSERT policy is created: clients
-- can never publish, only the trigger (table owner) sends.

CREATE POLICY "audit_logs_receive_permitted" ON realtime.messages
FOR SELECT TO authenticated
USING (
  realtime.messages.extension = 'broadcast'
  AND (SELECT realtime.topic()) = 'audit-logs'
  AND private.has_permission((SELECT auth.uid()), 'audit_logs.view')
);
