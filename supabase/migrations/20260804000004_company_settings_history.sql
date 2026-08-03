-- Migration: Company settings change history (powers the "Audit & Change
-- History" tab on /settings). Append-only snapshot table fed by an AFTER
-- UPDATE trigger on private.company_settings — every TIN/ATP revision is
-- preserved with its effective date range (valid_from → valid_to) and the
-- staff member responsible, supporting BIR/tax regulatory compliance.
--
-- DMVault hardening:
--   * table in `private`, security_invoker view in `api`
--   * append-only: authenticated callers get SELECT only — the SECURITY
--     DEFINER trigger is the sole writer (same pattern as file_ledger)
--   * pinned search_path on the trigger function

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. TABLE
-- ══════════════════════════════════════════════════════════════════════════════

CREATE TABLE private.company_settings_history (
  history_id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  settings_id        integer     NOT NULL REFERENCES private.company_settings(id) ON DELETE CASCADE,
  company_name       text        NOT NULL,
  registered_address text        NOT NULL,
  tin                text        NOT NULL,
  vat_status         text        NOT NULL,
  contact_info       text        NOT NULL,
  printer_name       text,
  printer_tin        text,
  atp_number         text,
  atp_date_issued    date,
  -- Who performed the update (NULL if the staff account is later removed).
  changed_by         uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  -- Effective window of THIS snapshot: it became current at valid_from
  -- (the row's previous updated_at) and was superseded at valid_to.
  valid_from         timestamptz NOT NULL,
  valid_to           timestamptz NOT NULL,
  changed_at         timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.company_settings_history ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_company_settings_history_changed_at
  ON private.company_settings_history(changed_at DESC);

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. TRIGGER — snapshot the OLD row on every update
-- ══════════════════════════════════════════════════════════════════════════════

-- SECURITY DEFINER is required: authenticated callers hold no INSERT grant on
-- the history table, so the trigger is the only writer (append-only).
CREATE FUNCTION private.log_company_settings_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO private.company_settings_history (
    settings_id,
    company_name, registered_address, tin, vat_status, contact_info,
    printer_name, printer_tin, atp_number, atp_date_issued,
    changed_by, valid_from, valid_to
  ) VALUES (
    OLD.id,
    OLD.company_name, OLD.registered_address, OLD.tin, OLD.vat_status, OLD.contact_info,
    OLD.printer_name, OLD.printer_tin, OLD.atp_number, OLD.atp_date_issued,
    (SELECT auth.uid()), OLD.updated_at, now()
  );
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.log_company_settings_change() FROM PUBLIC;

CREATE TRIGGER trg_company_settings_history
  AFTER UPDATE ON private.company_settings
  FOR EACH ROW
  EXECUTE FUNCTION private.log_company_settings_change();

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. RLS — read-only for settings viewers; no write policies (trigger-only)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE POLICY "company_settings_history_select" ON private.company_settings_history
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'settings.view'));

-- ══════════════════════════════════════════════════════════════════════════════
-- 4. GRANTS + API VIEW
-- ══════════════════════════════════════════════════════════════════════════════

-- Base-table grant is required: security_invoker views evaluate the caller's
-- privileges on BOTH the view and the underlying table (20260803000004 fix).
GRANT SELECT ON private.company_settings_history TO authenticated, service_role;

CREATE VIEW api.company_settings_history
WITH (security_invoker = on) AS
SELECT
  history_id,
  settings_id,
  company_name,
  registered_address,
  tin,
  vat_status,
  contact_info,
  printer_name,
  printer_tin,
  atp_number,
  atp_date_issued,
  changed_by,
  valid_from,
  valid_to,
  changed_at
FROM private.company_settings_history;

GRANT SELECT ON api.company_settings_history TO authenticated, service_role;
