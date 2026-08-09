-- Migration: Fix api.application_tasks missing assigned_to + due_date.
-- Root cause: the view was created in 20260801000001 as SELECT * — Postgres
-- expands `*` at view-creation time, so the columns added to
-- private.application_tasks by 20260806000002 (timeline module) never appeared
-- in the api view. PostgREST then rejected writes to `assigned_to`
-- (PGRST204 schema-cache miss) and reads of `due_date` (42703).
-- Fix mirrors the api.ip_applications recreation in 20260806000002:
-- CREATE OR REPLACE with an explicit column list (new columns appended at the
-- end keeps existing GRANTs and dependent objects intact).

CREATE OR REPLACE VIEW api.application_tasks
  WITH (security_invoker = on) AS
  SELECT task_id, application_id, title, description, is_completed,
         completed_by, completed_at, created_by, created_at,
         assigned_to, due_date
  FROM private.application_tasks;

-- Defensive: CREATE OR REPLACE preserves GRANTs, restate the full DML set from
-- 20260803000004 so the view stays usable even if rebuilt manually later.
GRANT SELECT, INSERT, UPDATE, DELETE ON api.application_tasks TO authenticated, service_role;

-- Force PostgREST to pick up the new view columns immediately.
NOTIFY pgrst, 'reload schema';
