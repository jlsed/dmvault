-- Migration: Base-table grants completing the notification fan-out grant chain.
--
-- Bug: inserting through api.notifications failed with
--   42501 'permission denied for table notifications'
-- even after the view-level INSERT grant (20260802000002). The
-- api.notifications view is security_invoker=on, so PostgreSQL also checks
-- privileges on the BASE TABLE as the invoking role — and
-- private.notifications never had any grants to begin with. Every other
-- private table behind an api view carries explicit base-table grants;
-- notifications was simply missing them.
--
-- RLS on private.notifications remains the enforcement layer: select → own
-- rows, insert → actor/self/applications.edit, update/delete → own rows.
-- These grants only allow the operation to reach the policy check.

GRANT SELECT, INSERT, UPDATE, DELETE ON private.notifications TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.notifications TO service_role;
