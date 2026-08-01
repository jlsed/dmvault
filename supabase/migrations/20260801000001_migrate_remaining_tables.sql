-- Migration: Migrate remaining tables (application_tasks, company_settings,
-- invoices, invoice_line_items, invoice_payments, notifications, backup_logs) from novault.
-- DMVault hardening:
--   * tables in `private`, security_invoker views in `api`
--   * scalar subqueries for (SELECT auth.uid()) in RLS policies
--   * zero USING(true) policies
--   * explicit foreign key constraints with ON DELETE actions

-- ══════════════════════════════════════════════════════════════════════════════
-- ENUMS & TYPES
-- ══════════════════════════════════════════════════════════════════════════════

CREATE TYPE private.invoice_status AS ENUM (
  'Draft', 'Issued', 'Paid', 'Partially Paid', 'Overdue', 'Cancelled', 'Void'
);

-- ══════════════════════════════════════════════════════════════════════════════
-- TABLES (private schema)
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── 1. application_tasks ────────────────────────────────────────────────────

CREATE TABLE private.application_tasks (
  task_id        uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id uuid        NOT NULL REFERENCES private.ip_applications(application_id) ON DELETE CASCADE,
  title          text        NOT NULL,
  description    text,
  is_completed   boolean     NOT NULL DEFAULT false,
  completed_by   uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  completed_at   timestamptz,
  created_by     uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE RESTRICT,
  created_at     timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.application_tasks ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_application_tasks_app_id ON private.application_tasks(application_id);
CREATE INDEX idx_application_tasks_status ON private.application_tasks(application_id, is_completed);

-- ─── 2. company_settings ─────────────────────────────────────────────────────

CREATE TABLE private.company_settings (
  id                 integer     PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  company_name       text        NOT NULL,
  registered_address text        NOT NULL,
  tin                text        NOT NULL,
  vat_status         text        NOT NULL,
  contact_info       text        NOT NULL,
  printer_name       text,
  printer_tin        text,
  atp_number         text,
  atp_date_issued    date,
  updated_at         timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.company_settings ENABLE ROW LEVEL SECURITY;

-- Seed initial single row if missing
INSERT INTO private.company_settings (id, company_name, registered_address, tin, vat_status, contact_info)
VALUES (1, 'DMV IP Consultancy', 'Manila, Philippines', '000-000-000-000', 'VAT Registered', 'contact@dmvip.com')
ON CONFLICT (id) DO NOTHING;

-- ─── 3. invoices ──────────────────────────────────────────────────────────────

CREATE TABLE private.invoices (
  invoice_id       uuid                   PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number   text                   UNIQUE,
  client_id        uuid                   NOT NULL REFERENCES private.client_profiles(client_id) ON DELETE RESTRICT,
  application_id   uuid                   NOT NULL REFERENCES private.ip_applications(application_id) ON DELETE RESTRICT,
  issue_date       date                   NOT NULL DEFAULT CURRENT_DATE,
  due_date         date,
  status           private.invoice_status NOT NULL DEFAULT 'Draft',
  notes            text,
  vatable_sales    numeric(12, 2)         NOT NULL DEFAULT 0.00,
  vat_amount       numeric(12, 2)         NOT NULL DEFAULT 0.00,
  vat_exempt_sales numeric(12, 2)         NOT NULL DEFAULT 0.00,
  zero_rated_sales numeric(12, 2)         NOT NULL DEFAULT 0.00,
  total_amount     numeric(12, 2)         NOT NULL DEFAULT 0.00,
  amount_paid      numeric(12, 2)         NOT NULL DEFAULT 0.00,
  ewt_amount       numeric(12, 2)         NOT NULL DEFAULT 0.00,
  created_by       uuid                   NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE RESTRICT,
  created_at       timestamptz            NOT NULL DEFAULT now(),
  updated_at       timestamptz            NOT NULL DEFAULT now()
);

ALTER TABLE private.invoices ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_invoices_client_id ON private.invoices(client_id);
CREATE INDEX idx_invoices_application_id ON private.invoices(application_id);
CREATE INDEX idx_invoices_status ON private.invoices(status);

-- ─── 4. invoice_line_items ────────────────────────────────────────────────────

CREATE TABLE private.invoice_line_items (
  line_item_id uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id   uuid           NOT NULL REFERENCES private.invoices(invoice_id) ON DELETE CASCADE,
  description  text           NOT NULL,
  quantity     integer        NOT NULL DEFAULT 1 CHECK (quantity > 0),
  unit_cost    numeric(12, 2) NOT NULL DEFAULT 0.00,
  total_amount numeric(12, 2) NOT NULL DEFAULT 0.00,
  line_type    text           NOT NULL DEFAULT 'professional_fee',
  is_vatable   boolean        NOT NULL DEFAULT true,
  sort_order   integer        NOT NULL DEFAULT 0,
  created_at   timestamptz    NOT NULL DEFAULT now()
);

ALTER TABLE private.invoice_line_items ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_invoice_line_items_invoice_id ON private.invoice_line_items(invoice_id);

-- ─── 5. invoice_payments ─────────────────────────────────────────────────────

CREATE TABLE private.invoice_payments (
  payment_id       uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id       uuid           NOT NULL REFERENCES private.invoices(invoice_id) ON DELETE RESTRICT,
  receipt_number   text,
  amount           numeric(12, 2) NOT NULL CHECK (amount > 0),
  payment_date     date           NOT NULL DEFAULT CURRENT_DATE,
  payment_method   text           NOT NULL,
  ewt_amount       numeric(12, 2) NOT NULL DEFAULT 0.00,
  ewt_rate         numeric(5, 4),
  notes            text,
  proof_image_path text,
  recorded_by      uuid           NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE RESTRICT,
  created_at       timestamptz    NOT NULL DEFAULT now()
);

ALTER TABLE private.invoice_payments ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_invoice_payments_invoice_id ON private.invoice_payments(invoice_id);

-- ─── 6. notifications ─────────────────────────────────────────────────────────

CREATE TABLE private.notifications (
  id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  actor_id   uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  title      text        NOT NULL,
  message    text        NOT NULL,
  link       text,
  is_read    boolean     NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.notifications ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_notifications_user_read ON private.notifications(user_id, is_read);
CREATE INDEX idx_notifications_user_created ON private.notifications(user_id, created_at DESC);

-- ─── 7. backup_logs ──────────────────────────────────────────────────────────

CREATE TABLE private.backup_logs (
  id               uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at       timestamptz NOT NULL DEFAULT now(),
  backup_type      text        NOT NULL,
  status           text        NOT NULL,
  db_file_name     text,
  db_file_size     bigint,
  storage_size     bigint,
  duration_seconds integer,
  error_message    text,
  triggered_by     uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  completed_at     timestamptz
);

ALTER TABLE private.backup_logs ENABLE ROW LEVEL SECURITY;

-- ══════════════════════════════════════════════════════════════════════════════
-- API VIEWS (api schema, security_invoker = on)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE VIEW api.application_tasks WITH (security_invoker = on) AS
SELECT * FROM private.application_tasks;
GRANT SELECT ON api.application_tasks TO authenticated, service_role;

CREATE VIEW api.company_settings WITH (security_invoker = on) AS
SELECT * FROM private.company_settings;
GRANT SELECT ON api.company_settings TO authenticated, service_role;

CREATE VIEW api.invoices WITH (security_invoker = on) AS
SELECT * FROM private.invoices;
GRANT SELECT ON api.invoices TO authenticated, service_role;

CREATE VIEW api.invoice_line_items WITH (security_invoker = on) AS
SELECT * FROM private.invoice_line_items;
GRANT SELECT ON api.invoice_line_items TO authenticated, service_role;

CREATE VIEW api.invoice_payments WITH (security_invoker = on) AS
SELECT * FROM private.invoice_payments;
GRANT SELECT ON api.invoice_payments TO authenticated, service_role;

CREATE VIEW api.notifications WITH (security_invoker = on) AS
SELECT * FROM private.notifications;
GRANT SELECT ON api.notifications TO authenticated, service_role;

CREATE VIEW api.backup_logs WITH (security_invoker = on) AS
SELECT * FROM private.backup_logs;
GRANT SELECT ON api.backup_logs TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- RLS POLICIES
-- ══════════════════════════════════════════════════════════════════════════════

-- ─── 1. application_tasks Policies ───────────────────────────────────────────

CREATE POLICY "application_tasks_select" ON private.application_tasks
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'applications.view'));

CREATE POLICY "application_tasks_insert" ON private.application_tasks
FOR INSERT TO authenticated
WITH CHECK (private.has_permission((SELECT auth.uid()), 'applications.edit'));

CREATE POLICY "application_tasks_update" ON private.application_tasks
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'applications.edit'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'applications.edit'));

CREATE POLICY "application_tasks_delete" ON private.application_tasks
FOR DELETE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'applications.edit'));

-- ─── 2. company_settings Policies ────────────────────────────────────────────

CREATE POLICY "company_settings_select" ON private.company_settings
FOR SELECT TO authenticated
USING (
  private.has_permission((SELECT auth.uid()), 'settings.view') OR
  private.has_permission((SELECT auth.uid()), 'invoices.view')
);

CREATE POLICY "company_settings_update" ON private.company_settings
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.company'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'settings.company'));

-- ─── 3. invoices Policies ─────────────────────────────────────────────────────

CREATE POLICY "invoices_select" ON private.invoices
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.view'));

CREATE POLICY "invoices_insert" ON private.invoices
FOR INSERT TO authenticated
WITH CHECK (private.has_permission((SELECT auth.uid()), 'invoices.create'));

CREATE POLICY "invoices_update" ON private.invoices
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.edit'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'invoices.edit'));

-- ─── 4. invoice_line_items Policies ───────────────────────────────────────────

CREATE POLICY "invoice_line_items_select" ON private.invoice_line_items
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.view'));

CREATE POLICY "invoice_line_items_insert" ON private.invoice_line_items
FOR INSERT TO authenticated
WITH CHECK (
  private.has_permission((SELECT auth.uid()), 'invoices.edit') OR
  private.has_permission((SELECT auth.uid()), 'invoices.create')
);

CREATE POLICY "invoice_line_items_update" ON private.invoice_line_items
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.edit'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'invoices.edit'));

CREATE POLICY "invoice_line_items_delete" ON private.invoice_line_items
FOR DELETE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.edit'));

-- ─── 5. invoice_payments Policies ─────────────────────────────────────────────

CREATE POLICY "invoice_payments_select" ON private.invoice_payments
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.view'));

CREATE POLICY "invoice_payments_insert" ON private.invoice_payments
FOR INSERT TO authenticated
WITH CHECK (private.has_permission((SELECT auth.uid()), 'invoices.edit'));

CREATE POLICY "invoice_payments_update" ON private.invoice_payments
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'invoices.edit'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'invoices.edit'));

-- ─── 6. notifications Policies ────────────────────────────────────────────────

CREATE POLICY "notifications_select" ON private.notifications
FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()));

CREATE POLICY "notifications_update" ON private.notifications
FOR UPDATE TO authenticated
USING (user_id = (SELECT auth.uid()))
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "notifications_insert" ON private.notifications
FOR INSERT TO authenticated
WITH CHECK (
  actor_id = (SELECT auth.uid()) OR
  user_id = (SELECT auth.uid()) OR
  private.has_permission((SELECT auth.uid()), 'applications.edit')
);

CREATE POLICY "notifications_delete" ON private.notifications
FOR DELETE TO authenticated
USING (user_id = (SELECT auth.uid()));

-- ─── 7. backup_logs Policies ──────────────────────────────────────────────────

CREATE POLICY "backup_logs_select" ON private.backup_logs
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.view'));

CREATE POLICY "backup_logs_insert" ON private.backup_logs
FOR INSERT TO authenticated
WITH CHECK (private.has_permission((SELECT auth.uid()), 'settings.company'));

CREATE POLICY "backup_logs_update" ON private.backup_logs
FOR UPDATE TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.company'))
WITH CHECK (private.has_permission((SELECT auth.uid()), 'settings.company'));
