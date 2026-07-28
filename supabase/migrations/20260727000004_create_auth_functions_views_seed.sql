-- Migration: API views, functions, triggers, and seed data for login module

-- ══════════════════════════════════════════════════════════════════════════════
-- VIEWS (all security_invoker = on — RLS on private tables always applies)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.user_profiles
  WITH (security_invoker = on) AS
  SELECT user_id, role, first_name, middle_name, last_name,
         is_active, contact_number, address, created_at, updated_at
  FROM private.user_profiles
  WHERE is_active = true;

CREATE VIEW api.user_secret
  WITH (security_invoker = on) AS
  SELECT user_id, encrypted_private_key, public_key, pk_salt, pk_nonce,
         recovery_encrypted_private_key, recovery_salt, recovery_nonce, created_at
  FROM private.user_secret;

CREATE VIEW api.audit_logs
  WITH (security_invoker = on) AS
  SELECT log_id, actor_id, details, severity_level, ip_address,
         event_type, changes, "timestamp"
  FROM private.audit_logs;

CREATE VIEW api.roles
  WITH (security_invoker = on) AS
  SELECT role_id, name, description, is_system, created_at, updated_at
  FROM private.roles;

CREATE VIEW api.permissions
  WITH (security_invoker = on) AS
  SELECT permission_id, key, label, description, category, sort_order
  FROM private.permissions;

CREATE VIEW api.role_permissions
  WITH (security_invoker = on) AS
  SELECT role, permission_id, granted_at, granted_by
  FROM private.role_permissions;

CREATE VIEW api.user_permissions
  WITH (security_invoker = on) AS
  SELECT user_id, permission_id, granted_at, granted_by
  FROM private.user_permissions;

-- View grants
GRANT SELECT ON api.user_profiles TO authenticated, service_role;
GRANT SELECT ON api.user_secret TO authenticated, service_role;
GRANT SELECT ON api.audit_logs TO authenticated, service_role;
GRANT SELECT ON api.roles TO authenticated, service_role;
GRANT SELECT ON api.permissions TO authenticated, service_role;
GRANT SELECT ON api.role_permissions TO authenticated, service_role;
GRANT SELECT ON api.user_permissions TO authenticated, service_role;

-- Allow INSERT/UPDATE through simple views (they pass through to private tables)
GRANT INSERT, UPDATE ON api.user_profiles TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.user_secret TO authenticated, service_role;
GRANT INSERT ON api.audit_logs TO authenticated, service_role;
GRANT INSERT, UPDATE, DELETE ON api.role_permissions TO authenticated, service_role;
GRANT INSERT, DELETE ON api.user_permissions TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.roles TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.permissions TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- FUNCTIONS
-- ══════════════════════════════════════════════════════════════════════════════

-- Get current user's own profile (SECURITY INVOKER — RLS applies)
CREATE FUNCTION api.get_my_profile()
RETURNS SETOF private.user_profiles
LANGUAGE sql
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT * FROM private.user_profiles
  WHERE user_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION api.get_my_profile FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.get_my_profile TO authenticated;

-- Log failed login attempts (called after 5 consecutive failures)
-- SECURITY DEFINER required: queries auth.users to resolve email → user_id
CREATE FUNCTION api.log_failed_login(p_email text, p_ip_address text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_actor_id uuid;
  v_actor_name text;
  v_details text;
BEGIN
  -- Resolve email to user_id via auth.users + user_profiles
  SELECT up.user_id INTO v_actor_id
  FROM private.user_profiles up
  JOIN auth.users au ON au.id = up.user_id
  WHERE au.email = p_email
  LIMIT 1;

  IF v_actor_id IS NOT NULL THEN
    SELECT TRIM(
      COALESCE(LEFT(up.first_name, 1) || '. ', '') ||
      COALESCE(LEFT(up.middle_name, 1) || '. ', '') ||
      COALESCE(up.last_name, '')
    )
    INTO v_actor_name
    FROM private.user_profiles up
    WHERE up.user_id = v_actor_id;

    v_details := v_actor_name || ' Failed Login 5 times';
  ELSE
    v_details := 'Unknown Account tried to Login 5 times';
  END IF;

  INSERT INTO private.audit_logs (actor_id, details, severity_level, ip_address, event_type)
  VALUES (v_actor_id, v_details, 'warning', p_ip_address::inet, 'Failed Login');
END;
$$;

REVOKE ALL ON FUNCTION api.log_failed_login FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.log_failed_login TO authenticated;

-- Admin: create/update a user profile after invite
-- SECURITY DEFINER required: upserts profiles for other users
CREATE FUNCTION api.admin_create_user_profile(
  p_user_id uuid,
  p_first_name text,
  p_middle_name text,
  p_last_name text,
  p_role text DEFAULT 'User'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, public
AS $$
BEGIN
  UPDATE private.user_profiles
  SET first_name  = p_first_name,
      middle_name = p_middle_name,
      last_name   = p_last_name,
      role        = p_role
  WHERE user_id = p_user_id;

  -- If trigger hasn't fired yet (edge case), insert instead
  IF NOT FOUND THEN
    INSERT INTO private.user_profiles (user_id, first_name, middle_name, last_name, role, is_active)
    VALUES (p_user_id, p_first_name, p_middle_name, p_last_name, p_role, true);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION api.admin_create_user_profile FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.admin_create_user_profile TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- TRIGGERS
-- ══════════════════════════════════════════════════════════════════════════════

-- Auto-update updated_at on user_profiles and roles
CREATE FUNCTION private.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER user_profiles_set_updated_at
  BEFORE UPDATE ON private.user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER roles_set_updated_at
  BEFORE UPDATE ON private.roles
  FOR EACH ROW
  EXECUTE FUNCTION private.set_updated_at();

-- Auto-create profile row when a new auth user signs up
CREATE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, public
AS $$
BEGIN
  INSERT INTO private.user_profiles (user_id, role)
  VALUES (NEW.id, 'User');
  RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION private.handle_new_user();

-- ══════════════════════════════════════════════════════════════════════════════
-- SEED DATA
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── Roles ──────────────────────────────────────────────────────────────────

INSERT INTO private.roles (name, description, is_system) VALUES
  ('User',               'Default role for new signups. No permissions until assigned by an admin.', false),
  ('System Admin',       'Full system access. Cannot be restricted.',                                true),
  ('User Admin',         'Manages user accounts and role assignments.',                               true),
  ('Application Officer','Manages filing forms and submissions.',                                     true),
  ('Finance Officer',    'Manages invoices, payments, and financial reports.',                        true),
  ('Auditor',            'Read-only access to audit logs.',                                           true),
  ('Patent Team',        'Handles patent applications and related files.',                            true),
  ('TM Team',            'Handles trademark applications and related files.',                         true),
  ('Copyright Team',     'Handles copyright applications and related files.',                         true);

-- ─── Permissions ────────────────────────────────────────────────────────────

INSERT INTO private.permissions (key, label, description, category, sort_order) VALUES
  ('users.reset_password',  'Reset User Password',      'Allows resetting a user''s password and encryption keys', 'Users',        5),
  ('dashboard.view',        'View Dashboard',            'Access the main dashboard page.',                          'Dashboard',    100),
  ('applications.view',     'View Applications',         'View client IP applications.',                             'Applications', 200),
  ('applications.edit',     'Edit Applications',         'Modify existing applications.',                            'Applications', 202),
  ('applications.archive',  'Archive Applications',      'Archive and restore IP applications.',                     'Applications', 203),
  ('files.view',            'View Files',                'Browse and view stored files.',                            'Files',        300),
  ('files.upload',          'Upload Files',              'Upload new files to the system.',                          'Files',        301),
  ('files.download',        'Download Files',            'Download decrypted files.',                                'Files',        302),
  ('files.revision',        'Upload Revision',           'Add revisions to existing files.',                         'Files',        303),
  ('files.archive',         'Archive Files',             'Archive and restore files.',                               'Files',        304),
  ('clients.view',          'View Client Profiles',      'View client profile information.',                         'Clients',      400),
  ('clients.edit',          'Edit Client Profiles',      'Modify client profile details.',                           'Clients',      401),
  ('clients.archive',       'Archive Clients',           'Archive and restore client profiles.',                     'Clients',      402),
  ('invoices.view',         'View Invoices',             'View invoices and payment history.',                       'Invoices',     500),
  ('invoices.create',       'Create Invoices',           'Create new invoices.',                                     'Invoices',     501),
  ('invoices.edit',         'Edit Invoices',             'Modify or cancel existing invoices.',                      'Invoices',     502),
  ('reports.view',          'View Reports',              'Access the reports section.',                              'Reports',      600),
  ('reports.generate',      'Generate Reports',          'Generate and export reports.',                             'Reports',      601),
  ('users.view',            'View Users',                'View the user management list.',                           'Users',        700),
  ('users.create',          'Create Users',              'Invite new users to the system.',                          'Users',        701),
  ('users.edit',            'Edit Users',                'Modify user profiles and roles.',                          'Users',        702),
  ('users.archive',         'Archive Users',             'Deactivate user accounts.',                                'Users',        703),
  ('forms.view',            'View Filing Forms',         'Access filing form templates.',                            'Forms',        800),
  ('forms.submit',          'Submit Filing Forms',       'Submit completed filing forms.',                           'Forms',        801),
  ('audit_logs.view',       'View Audit Logs',           'View system audit trail.',                                 'Audit Logs',   900),
  ('settings.view',         'View Account Settings',     'Access personal account settings.',                        'Settings',     1000),
  ('settings.company',      'Manage Company Settings',   'Edit company BIR registration info.',                      'Settings',     1001),
  ('permissions.manage',    'Manage Role Permissions',   'Configure permission assignments for roles.',              'Permissions',  1100);

-- ─── Role ↔ Permission Mappings ────────────────────────────────────────────

-- Helper to look up permission_id by key
CREATE FUNCTION private._seed_role_perm(p_role text, p_key text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO private.role_permissions (role, permission_id)
  SELECT p_role, p.permission_id
  FROM private.permissions p
  WHERE p.key = p_key
  ON CONFLICT DO NOTHING;
END;
$$;

-- System Admin (minimal explicit grants — has_permission() bypasses checks)
SELECT private._seed_role_perm('System Admin', 'users.reset_password');

-- User Admin
SELECT private._seed_role_perm('User Admin', 'users.reset_password');
SELECT private._seed_role_perm('User Admin', 'users.view');
SELECT private._seed_role_perm('User Admin', 'users.edit');
SELECT private._seed_role_perm('User Admin', 'users.archive');
SELECT private._seed_role_perm('User Admin', 'settings.view');
SELECT private._seed_role_perm('User Admin', 'permissions.manage');

-- Application Officer
SELECT private._seed_role_perm('Application Officer', 'dashboard.view');
SELECT private._seed_role_perm('Application Officer', 'files.view');
SELECT private._seed_role_perm('Application Officer', 'forms.view');
SELECT private._seed_role_perm('Application Officer', 'forms.submit');
SELECT private._seed_role_perm('Application Officer', 'settings.view');

-- Auditor
SELECT private._seed_role_perm('Auditor', 'dashboard.view');
SELECT private._seed_role_perm('Auditor', 'audit_logs.view');
SELECT private._seed_role_perm('Auditor', 'settings.view');

-- Finance Officer
SELECT private._seed_role_perm('Finance Officer', 'dashboard.view');
SELECT private._seed_role_perm('Finance Officer', 'invoices.view');
SELECT private._seed_role_perm('Finance Officer', 'invoices.create');
SELECT private._seed_role_perm('Finance Officer', 'invoices.edit');
SELECT private._seed_role_perm('Finance Officer', 'reports.view');
SELECT private._seed_role_perm('Finance Officer', 'reports.generate');
SELECT private._seed_role_perm('Finance Officer', 'settings.view');

-- Patent Team
SELECT private._seed_role_perm('Patent Team', 'dashboard.view');
SELECT private._seed_role_perm('Patent Team', 'applications.view');
SELECT private._seed_role_perm('Patent Team', 'applications.edit');
SELECT private._seed_role_perm('Patent Team', 'files.view');
SELECT private._seed_role_perm('Patent Team', 'files.upload');
SELECT private._seed_role_perm('Patent Team', 'files.download');
SELECT private._seed_role_perm('Patent Team', 'clients.view');
SELECT private._seed_role_perm('Patent Team', 'clients.edit');
SELECT private._seed_role_perm('Patent Team', 'settings.view');

-- TM Team
SELECT private._seed_role_perm('TM Team', 'dashboard.view');
SELECT private._seed_role_perm('TM Team', 'applications.view');
SELECT private._seed_role_perm('TM Team', 'applications.edit');
SELECT private._seed_role_perm('TM Team', 'files.view');
SELECT private._seed_role_perm('TM Team', 'files.upload');
SELECT private._seed_role_perm('TM Team', 'files.download');
SELECT private._seed_role_perm('TM Team', 'clients.view');
SELECT private._seed_role_perm('TM Team', 'clients.edit');
SELECT private._seed_role_perm('TM Team', 'settings.view');

-- Copyright Team
SELECT private._seed_role_perm('Copyright Team', 'applications.view');
SELECT private._seed_role_perm('Copyright Team', 'applications.edit');
SELECT private._seed_role_perm('Copyright Team', 'files.view');
SELECT private._seed_role_perm('Copyright Team', 'files.upload');
SELECT private._seed_role_perm('Copyright Team', 'files.download');
SELECT private._seed_role_perm('Copyright Team', 'files.revision');
SELECT private._seed_role_perm('Copyright Team', 'clients.view');
SELECT private._seed_role_perm('Copyright Team', 'clients.edit');
SELECT private._seed_role_perm('Copyright Team', 'settings.view');

-- Clean up seed helper
DROP FUNCTION private._seed_role_perm;
