-- Migration: Application module — client_profiles, ip_applications, lookup tables,
-- api views, RLS policies, get_my_permissions(), lookup seeds + demo seed data.
-- Ported from novault (filechain) with DMVault hardening:
--   * tables in `private`, security_invoker views in `api`
--   * inventor_names / contact_details as JSONB (not text[])
--   * team-based visibility enforced by RLS (was app-layer filter in filechain)
--   * zero USING(true) policies; no DELETE policies (archive-only)
-- NOTE: cascade-archiving of files under an application is intentionally deferred —
-- file_metadata arrives with the files module; its migration must add a trigger
-- (or FK action) that archives child rows when ip_applications.is_archived flips.

-- ══════════════════════════════════════════════════════════════════════════════
-- ENUM
-- ══════════════════════════════════════════════════════════════════════════════

CREATE TYPE private.ip_application_status AS ENUM (
  'Client Intake', 'Drafting', 'Filing', 'Examination', 'Publication', 'Grant', 'Completed'
);

-- ══════════════════════════════════════════════════════════════════════════════
-- TABLES
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── Lookup: type_of_invention ────────────────────────────────────────────────

CREATE TABLE private.type_of_invention (
  id         bigint      PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name       text        NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.type_of_invention ENABLE ROW LEVEL SECURITY;

-- ─── Lookup: pre_protection_status ────────────────────────────────────────────

CREATE TABLE private.pre_protection_status (
  id         bigint      PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name       text        NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.pre_protection_status ENABLE ROW LEVEL SECURITY;

-- ─── Lookup: type_of_office_action ────────────────────────────────────────────

CREATE TABLE private.type_of_office_action (
  id         bigint      PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name       text        NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.type_of_office_action ENABLE ROW LEVEL SECURITY;

-- ─── client_profiles ──────────────────────────────────────────────────────────

CREATE TABLE private.client_profiles (
  client_id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  is_individual      boolean     NOT NULL DEFAULT true,
  first_name         text        NOT NULL,
  last_name          text        NOT NULL,
  middle_name        text,
  email              text,
  mobile_number      text,
  nationality        text,
  company_name       text,
  company_address    text,
  tin                text,
  business_style     text,
  registered_address text,
  is_archived        boolean     NOT NULL DEFAULT false,
  archived_at        timestamptz,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.client_profiles ENABLE ROW LEVEL SECURITY;

-- ─── ip_applications ──────────────────────────────────────────────────────────

CREATE TABLE private.ip_applications (
  application_id           uuid                          PRIMARY KEY DEFAULT gen_random_uuid(),
  application_number       text,
  client_id                uuid                          NOT NULL REFERENCES private.client_profiles(client_id) ON DELETE RESTRICT,
  title_of_invention       text                          NOT NULL,
  type_of_invention_id     bigint                        NOT NULL REFERENCES private.type_of_invention(id) ON DELETE RESTRICT,
  pre_protection_status_id bigint                        REFERENCES private.pre_protection_status(id) ON DELETE SET NULL,
  type_of_office_action_id bigint                        REFERENCES private.type_of_office_action(id) ON DELETE SET NULL,
  status                   private.ip_application_status NOT NULL DEFAULT 'Client Intake',
  filling_date             date,
  ipophil_link             text,
  fees                     numeric(12, 2),
  deadline                 date,
  mailing_date             date,
  publication_date         date,
  inventor_names           jsonb                         NOT NULL DEFAULT '[]'::jsonb
    CHECK (jsonb_typeof(inventor_names) = 'array'),
  contact_details          jsonb                         NOT NULL DEFAULT '[]'::jsonb
    CHECK (jsonb_typeof(contact_details) = 'array'),
  link_to_folder           text,
  remarks                  text,
  team_assigned            text                          REFERENCES private.roles(name) ON DELETE SET NULL,
  is_archived              boolean                       NOT NULL DEFAULT false,
  archived_at              timestamptz,
  created_at               timestamptz                   NOT NULL DEFAULT now(),
  updated_at               timestamptz                   NOT NULL DEFAULT now()
);

ALTER TABLE private.ip_applications ENABLE ROW LEVEL SECURITY;

-- ─── Indexes ──────────────────────────────────────────────────────────────────
-- Every FK column gets an index; status/team are the hot RLS + filter columns.

CREATE INDEX idx_ip_applications_client ON private.ip_applications(client_id);
CREATE INDEX idx_ip_applications_status ON private.ip_applications(status);
CREATE INDEX idx_ip_applications_team ON private.ip_applications(team_assigned);
CREATE INDEX idx_ip_applications_type ON private.ip_applications(type_of_invention_id);
CREATE INDEX idx_ip_applications_created ON private.ip_applications(created_at DESC);
CREATE INDEX idx_ip_applications_active ON private.ip_applications(is_archived) WHERE is_archived = false;
CREATE INDEX idx_client_profiles_active ON private.client_profiles(is_archived) WHERE is_archived = false;

-- ─── updated_at triggers (reuses auth-module helper) ──────────────────────────

CREATE TRIGGER client_profiles_set_updated_at
  BEFORE UPDATE ON private.client_profiles
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER ip_applications_set_updated_at
  BEFORE UPDATE ON private.ip_applications
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- ─── Grants on private tables ─────────────────────────────────────────────────
-- No DELETE for authenticated: removal happens via is_archived, never hard delete.

GRANT SELECT, INSERT, UPDATE ON private.client_profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON private.ip_applications TO authenticated;
GRANT SELECT ON private.type_of_invention TO authenticated;
GRANT SELECT ON private.pre_protection_status TO authenticated;
GRANT SELECT ON private.type_of_office_action TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON private.client_profiles TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.ip_applications TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.type_of_invention TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.pre_protection_status TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.type_of_office_action TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- HELPER: current user's role name (mirrors has_permission() hardening)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE FUNCTION private.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT role FROM private.user_profiles WHERE user_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION private.current_user_role() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.current_user_role() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- RLS POLICIES
-- Team scoping (filechain applied this in the page loader): System Admin sees
-- everything; other roles only see applications assigned to their team.
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── client_profiles ──────────────────────────────────────────────────────────

CREATE POLICY "client_profiles_select" ON private.client_profiles
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'clients.view'));

CREATE POLICY "client_profiles_insert" ON private.client_profiles
  FOR INSERT TO authenticated
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'clients.edit'));

CREATE POLICY "client_profiles_update" ON private.client_profiles
  FOR UPDATE TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'clients.edit'))
  WITH CHECK (private.has_permission((SELECT auth.uid()), 'clients.edit'));

-- ─── ip_applications ──────────────────────────────────────────────────────────

CREATE POLICY "ip_applications_select" ON private.ip_applications
  FOR SELECT TO authenticated
  USING (
    private.has_permission((SELECT auth.uid()), 'applications.view')
    AND (
      private.current_user_role() = 'System Admin'
      OR team_assigned = private.current_user_role()
    )
  );

CREATE POLICY "ip_applications_insert" ON private.ip_applications
  FOR INSERT TO authenticated
  WITH CHECK (
    private.has_permission((SELECT auth.uid()), 'applications.edit')
    AND (
      private.current_user_role() = 'System Admin'
      OR team_assigned = private.current_user_role()
    )
  );

-- One UPDATE policy covers both editors and archivers; the app layer decides
-- which columns it writes (archive action only touches is_archived/archived_at).
CREATE POLICY "ip_applications_update" ON private.ip_applications
  FOR UPDATE TO authenticated
  USING (
    (
      private.has_permission((SELECT auth.uid()), 'applications.edit')
      OR private.has_permission((SELECT auth.uid()), 'applications.archive')
    )
    AND (
      private.current_user_role() = 'System Admin'
      OR team_assigned = private.current_user_role()
    )
  )
  WITH CHECK (
    (
      private.has_permission((SELECT auth.uid()), 'applications.edit')
      OR private.has_permission((SELECT auth.uid()), 'applications.archive')
    )
    AND (
      private.current_user_role() = 'System Admin'
      OR team_assigned = private.current_user_role()
    )
  );

-- ─── lookup tables (read-only for users with application access) ─────────────

CREATE POLICY "type_of_invention_select" ON private.type_of_invention
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'applications.view'));

CREATE POLICY "pre_protection_status_select" ON private.pre_protection_status
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'applications.view'));

CREATE POLICY "type_of_office_action_select" ON private.type_of_office_action
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'applications.view'));

-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEWS (security_invoker = on — RLS on private tables always applies)
-- FK id columns are exposed so PostgREST can embed the related views.
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.client_profiles
  WITH (security_invoker = on) AS
  SELECT client_id, is_individual, first_name, last_name, middle_name, email,
         mobile_number, nationality, company_name, company_address, tin,
         business_style, registered_address, is_archived, archived_at,
         created_at, updated_at
  FROM private.client_profiles
  WHERE is_archived = false;

CREATE VIEW api.ip_applications
  WITH (security_invoker = on) AS
  SELECT application_id, application_number, client_id, title_of_invention,
         type_of_invention_id, pre_protection_status_id, type_of_office_action_id,
         status, filling_date, ipophil_link, fees, deadline, mailing_date,
         publication_date, inventor_names, contact_details, link_to_folder,
         remarks, team_assigned, is_archived, archived_at, created_at, updated_at
  FROM private.ip_applications
  WHERE is_archived = false;

CREATE VIEW api.type_of_invention
  WITH (security_invoker = on) AS
  SELECT id, name, created_at FROM private.type_of_invention;

CREATE VIEW api.pre_protection_status
  WITH (security_invoker = on) AS
  SELECT id, name, created_at FROM private.pre_protection_status;

CREATE VIEW api.type_of_office_action
  WITH (security_invoker = on) AS
  SELECT id, name, created_at FROM private.type_of_office_action;

GRANT SELECT ON api.client_profiles TO authenticated, service_role;
GRANT SELECT ON api.ip_applications TO authenticated, service_role;
GRANT SELECT ON api.type_of_invention TO authenticated, service_role;
GRANT SELECT ON api.pre_protection_status TO authenticated, service_role;
GRANT SELECT ON api.type_of_office_action TO authenticated, service_role;

-- Allow INSERT/UPDATE through the simple views (RLS policies still gate writes)
GRANT INSERT, UPDATE ON api.client_profiles TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.ip_applications TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- FUNCTION: effective permission keys for the current user
-- SECURITY DEFINER required: role_permissions / permissions are RLS-gated to
-- permissions.manage, so a plain invoker could not resolve its own grants.
-- Returns data for the CALLER only (same trust pattern as get_my_profile).
-- ══════════════════════════════════════════════════════════════════════════════

CREATE FUNCTION api.get_my_permissions()
RETURNS text[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_role text;
  v_keys text[];
BEGIN
  SELECT role INTO v_role
  FROM private.user_profiles
  WHERE user_id = (SELECT auth.uid());

  IF v_role IS NULL THEN
    RETURN '{}';
  END IF;

  -- System Admin bypasses all checks (matches private.has_permission)
  IF v_role = 'System Admin' THEN
    SELECT coalesce(array_agg(p.key ORDER BY p.key), '{}')
    INTO v_keys
    FROM private.permissions p;
    RETURN v_keys;
  END IF;

  SELECT coalesce(array_agg(DISTINCT p.key), '{}')
  INTO v_keys
  FROM private.permissions p
  WHERE EXISTS (
      SELECT 1
      FROM private.user_permissions up
      WHERE up.permission_id = p.permission_id
        AND up.user_id = (SELECT auth.uid())
    )
    OR EXISTS (
      SELECT 1
      FROM private.role_permissions rp
      WHERE rp.permission_id = p.permission_id
        AND rp.role = v_role
    );

  RETURN v_keys;
END;
$$;

REVOKE ALL ON FUNCTION api.get_my_permissions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_my_permissions() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- SEED DATA: lookup tables (exact values ported from novault)
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.type_of_invention (id, name) OVERRIDING SYSTEM VALUE VALUES
  (1, 'Patent'),
  (2, 'Utility Model'),
  (3, 'Industrial Design'),
  (4, 'Trademark'),
  (5, 'Copyright')
ON CONFLICT (id) DO NOTHING;

INSERT INTO private.pre_protection_status (id, name) OVERRIDING SYSTEM VALUE VALUES
  (1, 'IP Assessment'),
  (2, 'Awaiting full disclosure'),
  (3, 'For drafting'),
  (4, 'Awaiting requirements'),
  (5, 'Filed to IPOPHIL'),
  (6, 'With adverse information'),
  (7, 'For filling'),
  (8, 'Not for filling')
ON CONFLICT (id) DO NOTHING;

INSERT INTO private.type_of_office_action (id, name) OVERRIDING SYSTEM VALUE VALUES
  (1, 'Acknowledgement and Accordance of Filing Date'),
  (2, 'Registrability Report'),
  (3, 'Formality Examination Report'),
  (4, 'Subsequent Formality Examination Report'),
  (5, 'Notice of Publication'),
  (6, 'Substantive Examination Report'),
  (7, 'Subsequent Substantive Examination Report'),
  (8, 'Notice of Withdrawal'),
  (9, 'Notice of Revival'),
  (10, 'Notice of Allowance'),
  (11, 'Issuance of Registration Certificate'),
  (12, 'Issuance of LP Certificate'),
  (13, 'Supplementary Office Action'),
  (14, 'Notice of UM Conversion'),
  (15, 'Notice to Pay Annual Fee'),
  (16, 'Notice of Incomplete Application'),
  (17, 'Notice of Denial Request'),
  (18, 'Completion of Final Requirements')
ON CONFLICT (id) DO NOTHING;

-- Keep identity sequences ahead of the explicitly seeded ids
SELECT setval('private.type_of_invention_id_seq', (SELECT max(id) FROM private.type_of_invention));
SELECT setval('private.pre_protection_status_id_seq', (SELECT max(id) FROM private.pre_protection_status));
SELECT setval('private.type_of_office_action_id_seq', (SELECT max(id) FROM private.type_of_office_action));

-- ══════════════════════════════════════════════════════════════════════════════
-- DEMO SEED DATA (development/visual verification only — strip before cutover)
-- 4 clients + 10 applications across all statuses, types, and team assignments.
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.client_profiles (
  client_id, is_individual, first_name, last_name, middle_name, email,
  mobile_number, nationality, company_name, company_address
) VALUES
  ('a0000000-0000-4000-8000-000000000001', true,  'Juan',    'Dela Cruz', 'Mercado',  'juan.delacruz@example.com',   '+63 917 555 0101', 'Filipino', NULL, NULL),
  ('a0000000-0000-4000-8000-000000000002', true,  'Maria',   'Santos',    NULL,       'maria.santos@example.com',    '+63 918 555 0102', 'Filipino', NULL, NULL),
  ('a0000000-0000-4000-8000-000000000003', false, 'Ricardo', 'Lim',       'Tan',      'rlim@acmeventures.ph',       '+63 919 555 0103', 'Filipino', 'Acme Ventures Corp.', 'Legazpi Village, Makati City'),
  ('a0000000-0000-4000-8000-000000000004', false, 'Andrea',  'Reyes',     NULL,       'andrea@brightlabs.io',        '+63 920 555 0104', 'Filipino', 'BrightLabs Innovations Inc.', 'IT Park, Cebu City')
ON CONFLICT (client_id) DO NOTHING;

INSERT INTO private.ip_applications (
  application_id, application_number, client_id, title_of_invention,
  type_of_invention_id, pre_protection_status_id, type_of_office_action_id,
  status, filling_date, fees, deadline, publication_date, inventor_names,
  contact_details, team_assigned, remarks, created_at
) VALUES
  ('b0000000-0000-4000-8000-000000000001', '1-2026-000101', 'a0000000-0000-4000-8000-000000000001', 'Portable Water Purification Device',
   1, 5, 3, 'Filing', '2026-03-02', 18500.00, '2026-09-15', NULL,
   '["Juan M. Dela Cruz", "Elena Villanueva"]', '["juan.delacruz@example.com", "+63 917 555 0101"]',
   'Patent Team', 'Awaiting formality examination report.', '2026-02-18 09:24:00+00'),
  ('b0000000-0000-4000-8000-000000000002', '1-2026-000102', 'a0000000-0000-4000-8000-000000000001', 'Foldable Solar Charger',
   2, 3, NULL, 'Drafting', NULL, NULL, '2026-08-30', NULL,
   '["Juan M. Dela Cruz"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Claims under review by drafting team.', '2026-03-11 14:05:00+00'),
  ('b0000000-0000-4000-8000-000000000003', NULL, 'a0000000-0000-4000-8000-000000000002', 'Ergonomic Chair Shell',
   3, 2, NULL, 'Client Intake', NULL, NULL, NULL, NULL,
   '["Maria Santos", "Paolo Gutierrez"]', '["maria.santos@example.com"]',
   'Patent Team', 'Waiting for full disclosure documents.', '2026-06-25 08:40:00+00'),
  ('b0000000-0000-4000-8000-000000000004', '1-2026-000104', 'a0000000-0000-4000-8000-000000000003', 'KapeKabuhayan Logo',
   4, 5, 5, 'Publication', '2026-01-20', 5200.00, NULL, '2026-07-01',
   '["Acme Ventures Corp."]', '["rlim@acmeventures.ph"]',
   'TM Team', 'Published in e-Gazette; monitoring opposition period.', '2026-01-08 10:12:00+00'),
  ('b0000000-0000-4000-8000-000000000005', NULL, 'a0000000-0000-4000-8000-000000000003', 'SariSari Pay Word Mark',
   4, 1, NULL, 'Client Intake', NULL, NULL, NULL, NULL,
   '["Acme Ventures Corp."]', '["rlim@acmeventures.ph", "+63 919 555 0103"]',
   'TM Team', 'Initial IP assessment scheduled.', '2026-07-14 16:45:00+00'),
  ('b0000000-0000-4000-8000-000000000006', '1-2026-000106', 'a0000000-0000-4000-8000-000000000004', 'Barangay Accounting Software',
   5, 5, 11, 'Grant', '2025-11-05', 3200.00, NULL, NULL,
   '["Andrea Reyes", "Kiko Mercado"]', '["andrea@brightlabs.io"]',
   'Copyright Team', 'Certificate of registration issued.', '2025-10-22 11:30:00+00'),
  ('b0000000-0000-4000-8000-000000000007', '1-2026-000107', 'a0000000-0000-4000-8000-000000000004', 'Interactive Learning Modules',
   5, NULL, NULL, 'Completed', '2025-08-12', 2800.00, NULL, NULL,
   '["Andrea Reyes"]', '["andrea@brightlabs.io", "+63 920 555 0104"]',
   'Copyright Team', 'Deposited with NLB; case closed.', '2025-07-30 13:55:00+00'),
  ('b0000000-0000-4000-8000-000000000008', '1-2026-000108', 'a0000000-0000-4000-8000-000000000002', 'Rice Hull Briquetting Machine',
   1, 5, 6, 'Examination', '2026-02-27', 24000.00, '2026-10-01', NULL,
   '["Maria Santos", "Jose Rizalino"]', '["maria.santos@example.com"]',
   'Patent Team', 'Substantive examination report received; response drafting.', '2026-02-05 09:00:00+00'),
  ('b0000000-0000-4000-8000-000000000009', '1-2026-000109', 'a0000000-0000-4000-8000-000000000001', 'Multi-Function Farm Tool',
   2, 5, 1, 'Filing', '2026-05-19', 9500.00, '2026-11-20', NULL,
   '["Juan M. Dela Cruz", "Lorna Batumbakal"]', '["juan.delacruz@example.com"]',
   'Patent Team', NULL, '2026-05-02 15:20:00+00'),
  ('b0000000-0000-4000-8000-000000000010', '1-2026-000110', 'a0000000-0000-4000-8000-000000000003', 'Bamboo Lamp Series',
   3, 5, 5, 'Publication', '2026-04-07', 7300.00, NULL, '2026-07-22',
   '["Ricardo Lim"]', '["rlim@acmeventures.ph"]',
   'TM Team', 'Notice of publication acknowledged.', '2026-03-28 10:48:00+00'),
  ('b0000000-0000-4000-8000-000000000011', '1-2026-000111', 'a0000000-0000-4000-8000-000000000001', 'Smart Crop Irrigation System',
   1, 5, 6, 'Examination', '2026-03-10', 22500.00, '2026-10-15', NULL,
   '["Juan M. Dela Cruz", "Arnel Custodio"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Awaiting responses to examination report.', '2026-02-19 10:00:00+00'),
  ('b0000000-0000-4000-8000-000000000012', '1-2026-000112', 'a0000000-0000-4000-8000-000000000002', 'Eco-friendly Biodegradable Straws',
   2, 5, 2, 'Examination', '2026-04-12', 8200.00, '2026-11-01', NULL,
   '["Maria Santos"]', '["maria.santos@example.com"]',
   'Patent Team', 'Reviewing registrability report.', '2026-03-20 11:30:00+00'),
  ('b0000000-0000-4000-8000-000000000013', '1-2026-000113', 'a0000000-0000-4000-8000-000000000003', 'Modular Bamboo Wall Panels',
   3, 5, 5, 'Publication', '2026-05-01', 7500.00, NULL, '2026-08-25',
   '["Ricardo Lim", "Gerry Salcedo"]', '["rlim@acmeventures.ph"]',
   'TM Team', 'Monitoring publication period.', '2026-04-10 09:15:00+00'),
  ('b0000000-0000-4000-8000-000000000014', '1-2026-000114', 'a0000000-0000-4000-8000-000000000004', 'BrightPay Logo Mark',
   4, 5, 10, 'Grant', '2026-01-15', 5200.00, NULL, NULL,
   '["Andrea Reyes"]', '["andrea@brightlabs.io"]',
   'TM Team', 'Notice of allowance received, processing fees.', '2026-01-05 14:00:00+00'),
  ('b0000000-0000-4000-8000-000000000015', NULL, 'a0000000-0000-4000-8000-000000000001', 'IoT Household Power Monitor',
   1, 3, NULL, 'Drafting', NULL, NULL, '2026-09-30', NULL,
   '["Juan M. Dela Cruz"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Drafting of claims underway.', '2026-06-01 08:00:00+00'),
  ('b0000000-0000-4000-8000-000000000016', '1-2026-000116', 'a0000000-0000-4000-8000-000000000002', 'Hydroponic Nutrient Mixture',
   2, 5, 3, 'Filing', '2026-06-10', 9000.00, '2026-12-15', NULL,
   '["Maria Santos", "Dr. Felipe Castro"]', '["maria.santos@example.com"]',
   'Patent Team', 'Filing completed, awaiting formality exam.', '2026-05-28 10:30:00+00'),
  ('b0000000-0000-4000-8000-000000000017', '1-2026-000117', 'a0000000-0000-4000-8000-000000000003', 'Acme Logistics Tracking System',
   5, 5, 11, 'Grant', '2025-12-01', 3200.00, NULL, NULL,
   '["Ricardo Lim"]', '["rlim@acmeventures.ph"]',
   'Copyright Team', 'Registration certificate issued.', '2025-11-15 16:00:00+00'),
  ('b0000000-0000-4000-8000-000000000018', '1-2026-000118', 'a0000000-0000-4000-8000-000000000004', 'BrightOS Source Code v1',
   5, NULL, NULL, 'Completed', '2025-09-10', 2800.00, NULL, NULL,
   '["Andrea Reyes", "Lito Lapid"]', '["andrea@brightlabs.io"]',
   'Copyright Team', 'NLB deposit complete, closed.', '2025-08-20 13:00:00+00'),
  ('b0000000-0000-4000-8000-000000000019', NULL, 'a0000000-0000-4000-8000-000000000001', 'Self-cooling Beverage Can',
   1, 2, NULL, 'Client Intake', NULL, NULL, NULL, NULL,
   '["Juan M. Dela Cruz"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Awaiting complete technical specification.', '2026-07-20 09:00:00+00'),
  ('b0000000-0000-4000-8000-000000000020', '1-2026-000120', 'a0000000-0000-4000-8000-000000000002', 'Bamboo Fiber Textile Weave',
   3, 5, 1, 'Filing', '2026-07-01', 7800.00, '2027-01-05', NULL,
   '["Maria Santos"]', '["maria.santos@example.com"]',
   'TM Team', 'FDD issued, waiting for formal examination.', '2026-06-15 15:45:00+00'),
  ('b0000000-0000-4000-8000-000000000021', '1-2026-000121', 'a0000000-0000-4000-8000-000000000003', 'Acme Food Delivery App UI',
   3, 5, 3, 'Filing', '2026-07-05', 7300.00, '2027-01-10', NULL,
   '["Ricardo Lim", "Sarah Geronimo"]', '["rlim@acmeventures.ph"]',
   'TM Team', 'Formality examination report received.', '2026-06-20 11:00:00+00'),
  ('b0000000-0000-4000-8000-000000000022', '1-2026-000122', 'a0000000-0000-4000-8000-000000000004', 'Smart Ring Health Monitor',
   1, 5, 3, 'Filing', '2026-05-20', 18500.00, '2026-11-25', NULL,
   '["Andrea Reyes", "Vic Sotto"]', '["andrea@brightlabs.io"]',
   'Patent Team', 'Filing fee paid, awaiting office action.', '2026-05-05 10:20:00+00'),
  ('b0000000-0000-4000-8000-000000000023', '1-2026-000123', 'a0000000-0000-4000-8000-000000000001', 'Solar Powered Pest Trap',
   2, 5, 5, 'Publication', '2026-02-15', 9500.00, NULL, '2026-08-01',
   '["Juan M. Dela Cruz"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Published in e-Gazette.', '2026-02-01 14:15:00+00'),
  ('b0000000-0000-4000-8000-000000000024', '1-2026-000124', 'a0000000-0000-4000-8000-000000000002', 'Eco-Clean Cleaning Agent',
   4, 5, 11, 'Grant', '2026-01-10', 5200.00, NULL, NULL,
   '["Maria Santos"]', '["maria.santos@example.com"]',
   'TM Team', 'Certificate of registration received.', '2025-12-20 09:30:00+00'),
  ('b0000000-0000-4000-8000-000000000025', NULL, 'a0000000-0000-4000-8000-000000000003', 'Acme Fintech Architecture',
   5, 1, NULL, 'Client Intake', NULL, NULL, NULL, NULL,
   '["Ricardo Lim"]', '["rlim@acmeventures.ph"]',
   'Copyright Team', 'Assessment meeting scheduled.', '2026-07-25 16:30:00+00'),
  ('b0000000-0000-4000-8000-000000000026', '1-2026-000126', 'a0000000-0000-4000-8000-000000000004', 'BrightLabs Smart Plug firmware',
   5, 5, 1, 'Filing', '2026-06-25', 3200.00, '2026-12-30', NULL,
   '["Andrea Reyes"]', '["andrea@brightlabs.io"]',
   'Copyright Team', 'Acknowledgement of filing received.', '2026-06-18 13:40:00+00'),
  ('b0000000-0000-4000-8000-000000000027', '1-2026-000127', 'a0000000-0000-4000-8000-000000000001', 'Multi-Purpose Folding Ladder',
   2, 5, 10, 'Grant', '2026-02-10', 9500.00, NULL, NULL,
   '["Juan M. Dela Cruz"]', '["juan.delacruz@example.com"]',
   'Patent Team', 'Awaiting certificate print.', '2026-01-28 11:20:00+00'),
  ('b0000000-0000-4000-8000-000000000028', '1-2026-000128', 'a0000000-0000-4000-8000-000000000002', 'High-efficiency Heat Exchanger',
   1, 5, 6, 'Examination', '2026-03-25', 24000.00, '2026-10-30', NULL,
   '["Maria Santos", "Engr. Leo Valdez"]', '["maria.santos@example.com"]',
   'Patent Team', 'Drafting response to examination report.', '2026-03-05 10:10:00+00'),
  ('b0000000-0000-4000-8000-000000000029', '1-2026-000129', 'a0000000-0000-4000-8000-000000000003', 'Acme Office Partition Design',
   3, 5, 5, 'Publication', '2026-04-15', 7300.00, NULL, '2026-07-30',
   '["Ricardo Lim"]', '["rlim@acmeventures.ph"]',
   'TM Team', 'Notice of publication issued.', '2026-04-02 09:45:00+00'),
  ('b0000000-0000-4000-8000-000000000030', NULL, 'a0000000-0000-4000-8000-000000000004', 'BrightLabs Home Automation App UI',
   3, 3, NULL, 'Drafting', NULL, NULL, '2026-09-10', NULL,
   '["Andrea Reyes"]', '["andrea@brightlabs.io"]',
   'TM Team', 'Wireframes under review by client.', '2026-07-15 15:00:00+00')
ON CONFLICT (application_id) DO NOTHING;
