-- Migration: system.details + system.backups view permissions — /settings → /system/* re-gate.
-- Powers the renamed /system/details (Company Details) and /system/backups
-- (Backups & Recovery) pages:
--   1. system.details + system.backups permission seeds (System Admin only) —
--      each page now has its own dedicated view key, like system.health.
--   2. RLS SELECT policies re-pointed from the retired settings.view:
--      company_settings (+ history) → system.details (the invoices.view OR
--      clause is preserved so Finance can still render BIR invoices);
--      backup_schedule + backup_logs → system.backups.
--   3. settings.view retirement — the key gated both pages but was seeded to
--      every role, which exposed Company Details and Backups to normal users.
--      All role/user grants are removed and the dead key is deleted so it can
--      no longer be assigned from the permission management UI.
--
-- Security notes:
--   * System Admin receives explicit role_permissions rows (matching the
--     system.health / archive.purge precedent) and also resolves every key
--     implicitly via private.get_my_permissions_impl().
--   * Write gates are untouched: settings.company still guards every UPDATE
--     policy and server action on these tables.
--   * No function body references settings.view (verified via pg_proc), so
--     deleting the key leaves no dangling references.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. SEED: system.details + system.backups permissions (System Admin only)
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES
  (
    'system.details',
    'View Company Details',
    'Allows viewing the Company Details page: BIR registration info and change history.',
    'System',
    401
  ),
  (
    'system.backups',
    'View Backups & Recovery',
    'Allows viewing the Backups & Recovery page: backup schedule, run history, and restore controls.',
    'System',
    402
  )
ON CONFLICT (key) DO NOTHING;

INSERT INTO private.role_permissions (role, permission_id)
SELECT 'System Admin', p.permission_id
FROM private.permissions p
WHERE p.key IN ('system.details', 'system.backups')
ON CONFLICT DO NOTHING;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. RLS: re-point SELECT policies from settings.view to the new dedicated keys
-- ══════════════════════════════════════════════════════════════════════════════

DROP POLICY "company_settings_select" ON private.company_settings;
CREATE POLICY "company_settings_select" ON private.company_settings
FOR SELECT TO authenticated
USING (
  private.has_permission((SELECT auth.uid()), 'system.details') OR
  private.has_permission((SELECT auth.uid()), 'invoices.view')
);

DROP POLICY "company_settings_history_select" ON private.company_settings_history;
CREATE POLICY "company_settings_history_select" ON private.company_settings_history
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'system.details'));

DROP POLICY "backup_schedule_select" ON private.backup_schedule;
CREATE POLICY "backup_schedule_select" ON private.backup_schedule
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'system.backups'));

DROP POLICY "backup_logs_select" ON private.backup_logs;
CREATE POLICY "backup_logs_select" ON private.backup_logs
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'system.backups'));

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. RETIRE: settings.view — strip every grant, then delete the dead key
-- ══════════════════════════════════════════════════════════════════════════════

DELETE FROM private.role_permissions rp
USING private.permissions p
WHERE p.permission_id = rp.permission_id
  AND p.key = 'settings.view';

DELETE FROM private.user_permissions up
USING private.permissions p
WHERE p.permission_id = up.permission_id
  AND p.key = 'settings.view';

DELETE FROM private.permissions
WHERE key = 'settings.view';
