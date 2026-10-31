-- ═══════════════════════════════════════════════════════════════════════════════
-- DMVault — re-seed the migration-owned rows destroyed by scripts/wipe-data.sql
-- (run via the Supabase SQL Editor, postgres role)
--
-- WHY: `TRUNCATE ... CASCADE` does not only truncate the tables it lists — it ALSO
-- truncates every table whose foreign key points at a listed table. Two
-- migration-owned seed tables point at private.user_profiles, which the wipe
-- destroys, so a wipe that predates the CASCADE-trap fix silently emptied them:
--
--   private.role_permissions (51 preset rows)
--     → every non-System-Admin role lost its whole permission set, so re-invited
--       staff would see nothing until the presets were rebuilt by hand.
--   private.backup_schedule (singleton, id = 1)
--     → /system/backups returns 500 ("Backup schedule is not configured yet")
--       and .github/workflows/backup.yml fails safe, stopping automated backups.
--   private.company_settings (singleton, id = 1)
--     → /system/details returns 404 ("Company settings are not configured yet").
--       The wipe deletes that row on purpose, but the app holds no INSERT grant on
--       it, so it can never be recreated from the UI — the page stays broken.
--
-- This script restores all three from the migration definitions. It is idempotent
-- (ON CONFLICT DO NOTHING) and safe to run against an intact database.
--
--  company_settings is restored with the PLACEHOLDER values that
--   20260801000001_migrate_remaining_tables.sql seeds. The real BIR header only
--   survives in the last good R2 dump (db_backup.dump → schema private, table
--   company_settings) — recover it from there if exact values are needed, or
--   re-enter them on /system/details. Do NOT print BIR invoices while the TIN
--   reads 000-000-000-000.
--
-- AFTER: run the verification queries at the bottom (expect the seed counts shown,
--        and zeros everywhere else), then re-enable the backup / reminder
--        workflows and the Vercel cron.
-- ═══════════════════════════════════════════════════════════════════════════════

BEGIN;

-- 1 ─ Company settings singleton (BIR invoice header/footer). Placeholder values,
--     exactly as seeded by 20260801000001_migrate_remaining_tables.sql — correct
--     them on /system/details (or lift the real row out of the last R2 dump).
INSERT INTO private.company_settings
    (id, company_name, registered_address, tin, vat_status, contact_info)
VALUES
    (1, 'DMV IP Consultancy', 'Manila, Philippines', '000-000-000-000',
     'VAT Registered', 'contact@dmvip.com')
ON CONFLICT (id) DO NOTHING;

-- 2 ─ Backup schedule singleton — the schedule gate consulted by
--     .github/workflows/backup.yml. Daily at 02:00 UTC, enabled: the state every
--     fresh environment starts in (20260806000003_backup_schedule.sql).
INSERT INTO private.backup_schedule
    (id, frequency, day_of_week, day_of_month, enabled)
VALUES
    (1, 'daily', 1, 1, true)
ON CONFLICT (id) DO NOTHING;

-- 3 ─ Role → permission presets. The single source of truth is the seed set spread
--     across seed_auth_data, create_files_module, archive_module,
--     system_health_module, 20260810000001_system_details_backups_permissions and
--     20260828000001_user_delete — replayed here in one statement. `settings.view`
--     grants are deliberately
--     absent: 20260810000001 retired that key from the catalog (the JOIN drops it
--     automatically). granted_by stays NULL because every staff account was wiped.
INSERT INTO private.role_permissions (role, permission_id)
SELECT v.role, p.permission_id
FROM (VALUES
    -- System Admin (also resolves every key implicitly via get_my_permissions_impl)
    ('System Admin',        'users.reset_password'),
    ('System Admin',        'archive.purge'),
    ('System Admin',        'system.health'),
    ('System Admin',        'system.details'),
    ('System Admin',        'system.backups'),
    ('System Admin',        'users.delete'),
    -- User Admin
    ('User Admin',          'users.reset_password'),
    ('User Admin',          'users.view'),
    ('User Admin',          'users.edit'),
    ('User Admin',          'users.archive'),
    ('User Admin',          'users.delete'),
    ('User Admin',          'permissions.manage'),
    -- Application Officer
    ('Application Officer', 'dashboard.view'),
    ('Application Officer', 'files.view'),
    ('Application Officer', 'forms.view'),
    ('Application Officer', 'forms.submit'),
    -- Auditor
    ('Auditor',             'dashboard.view'),
    ('Auditor',             'audit_logs.view'),
    -- Finance Officer
    ('Finance Officer',     'dashboard.view'),
    ('Finance Officer',     'invoices.view'),
    ('Finance Officer',     'invoices.create'),
    ('Finance Officer',     'invoices.edit'),
    ('Finance Officer',     'reports.view'),
    ('Finance Officer',     'reports.generate'),
    -- Patent Team
    ('Patent Team',         'dashboard.view'),
    ('Patent Team',         'applications.view'),
    ('Patent Team',         'applications.edit'),
    ('Patent Team',         'files.view'),
    ('Patent Team',         'files.upload'),
    ('Patent Team',         'files.download'),
    ('Patent Team',         'files.share'),
    ('Patent Team',         'clients.view'),
    ('Patent Team',         'clients.edit'),
    -- TM Team
    ('TM Team',             'dashboard.view'),
    ('TM Team',             'applications.view'),
    ('TM Team',             'applications.edit'),
    ('TM Team',             'files.view'),
    ('TM Team',             'files.upload'),
    ('TM Team',             'files.download'),
    ('TM Team',             'files.share'),
    ('TM Team',             'clients.view'),
    ('TM Team',             'clients.edit'),
    -- Copyright Team
    ('Copyright Team',      'applications.view'),
    ('Copyright Team',      'applications.edit'),
    ('Copyright Team',      'files.view'),
    ('Copyright Team',      'files.upload'),
    ('Copyright Team',      'files.download'),
    ('Copyright Team',      'files.revision'),
    ('Copyright Team',      'files.share'),
    ('Copyright Team',      'clients.view'),
    ('Copyright Team',      'clients.edit')
) AS v(role, permission_key)
JOIN private.permissions p ON p.key = v.permission_key
JOIN private.roles r ON r.name = v.role
ON CONFLICT (role, permission_id) DO NOTHING;

COMMIT;

-- ═══════════════════════════════════════════════════════════════════════════════
-- Verification — the restored rows (51 preset grants unless presets were edited)
-- plus the untouched business tables.
-- ═══════════════════════════════════════════════════════════════════════════════
SELECT 'private.company_settings (RESTORED=1)'      AS what, count(*) FROM private.company_settings
UNION ALL SELECT 'private.backup_schedule (RESTORED=1)',        count(*) FROM private.backup_schedule
UNION ALL SELECT 'private.role_permissions (RESTORED=51)',      count(*) FROM private.role_permissions
UNION ALL SELECT 'private.roles',                               count(*) FROM private.roles
UNION ALL SELECT 'private.permissions',                         count(*) FROM private.permissions
UNION ALL SELECT 'private.type_of_invention',                   count(*) FROM private.type_of_invention
UNION ALL SELECT 'private.pre_protection_status',               count(*) FROM private.pre_protection_status
UNION ALL SELECT 'private.type_of_office_action',               count(*) FROM private.type_of_office_action
UNION ALL SELECT 'private.user_profiles',                       count(*) FROM private.user_profiles
UNION ALL SELECT 'private.client_profiles',                     count(*) FROM private.client_profiles
UNION ALL SELECT 'private.ip_applications',                     count(*) FROM private.ip_applications
UNION ALL SELECT 'private.invoices',                            count(*) FROM private.invoices
ORDER BY 1;
