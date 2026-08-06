-- Migration: backup_schedule singleton powering the /settings/backups schedule gate.
-- The GitHub Actions backup workflow keeps a FIXED nightly cron (02:00 UTC); this row
-- decides whether a given night actually executes (daily / weekly / monthly / paused).
-- Schedule edits therefore take effect instantly, stay behind RLS, and are audited —
-- no app-generated commits to the workflow file.
-- DMVault hardening:
--   * table in `private`, security_invoker view in `api`
--   * scalar subqueries for (SELECT auth.uid()) in RLS policies
--   * zero USING(true) policies; singleton row — no INSERT/DELETE policies

CREATE TABLE private.backup_schedule (
  id           integer     PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  frequency    text        NOT NULL DEFAULT 'daily'
                           CHECK (frequency IN ('daily', 'weekly', 'monthly')),
  -- ISO-8601 day of week: 1 = Monday … 7 = Sunday (matches `date +%u` in the workflow)
  day_of_week  smallint    NOT NULL DEFAULT 1 CHECK (day_of_week BETWEEN 1 AND 7),
  -- Capped at 28 so the schedule is valid in every month
  day_of_month smallint    NOT NULL DEFAULT 1 CHECK (day_of_month BETWEEN 1 AND 28),
  enabled      boolean     NOT NULL DEFAULT true,
  updated_by   uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  updated_at   timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.backup_schedule ENABLE ROW LEVEL SECURITY;

INSERT INTO private.backup_schedule (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

CREATE VIEW api.backup_schedule WITH (security_invoker = on) AS
SELECT * FROM private.backup_schedule;

GRANT SELECT, UPDATE ON private.backup_schedule TO authenticated;
GRANT SELECT, UPDATE ON private.backup_schedule TO service_role;
GRANT SELECT, UPDATE ON api.backup_schedule TO authenticated, service_role;

CREATE POLICY "backup_schedule_select" ON private.backup_schedule
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.view'));

CREATE POLICY "backup_schedule_update" ON private.backup_schedule
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.company'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'settings.company'));
