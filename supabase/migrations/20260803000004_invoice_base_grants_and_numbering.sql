-- Migration: Fix missing base-table grants for the 20260801000001 tables and
-- port the invoice/receipt numbering + payment-sync triggers from novault.
--
-- Root cause of the /invoices 42501 errors: security_invoker views check the
-- INVOKER's privileges on the underlying base tables, but 20260801000001 only
-- granted SELECT on the api.* views — never on the private.* tables (same bug
-- class as the notifications fix in 20260803000003). This grants the base
-- tables for all six tables from that migration (invoices, invoice_line_items,
-- invoice_payments, application_tasks, company_settings, backup_logs) plus the
-- matching DML grants on their api views.
--
-- Also ported from novault (never migrated): the invoice_number / receipt_number
-- sequence generators and the update_invoice_on_payment bookkeeping trigger.
-- Functions live in `private` (not REST-exposed) with pinned search_path = ''.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. BASE TABLE GRANTS (authenticated — RLS still gates every row)
-- ══════════════════════════════════════════════════════════════════════════════

GRANT SELECT, INSERT, UPDATE ON private.invoices TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.invoice_line_items TO authenticated;
GRANT SELECT, INSERT, UPDATE ON private.invoice_payments TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.application_tasks TO authenticated;
GRANT SELECT, UPDATE ON private.company_settings TO authenticated;
GRANT SELECT, INSERT, UPDATE ON private.backup_logs TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON private.invoices TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.invoice_line_items TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.invoice_payments TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.application_tasks TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.company_settings TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.backup_logs TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. API VIEW DML GRANTS (auto-updatable security_invoker views)
-- ══════════════════════════════════════════════════════════════════════════════

GRANT SELECT, INSERT, UPDATE ON api.invoices TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON api.invoice_line_items TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON api.invoice_payments TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON api.application_tasks TO authenticated, service_role;
GRANT SELECT, UPDATE ON api.company_settings TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON api.backup_logs TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. NUMBERING SEQUENCES (ported from novault: INV-YYYY-000001 / RCT-YYYY-000001)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE SEQUENCE IF NOT EXISTS private.invoice_number_seq START 1;
CREATE SEQUENCE IF NOT EXISTS private.receipt_number_seq START 1;

GRANT USAGE ON private.invoice_number_seq TO authenticated, service_role;
GRANT USAGE ON private.receipt_number_seq TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 4. TRIGGER FUNCTIONS + TRIGGERS
-- ══════════════════════════════════════════════════════════════════════════════

-- Assigns the human-readable invoice number on insert (BIR receipt series).
CREATE OR REPLACE FUNCTION private.generate_invoice_number()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.invoice_number := 'INV-' || EXTRACT(YEAR FROM NEW.issue_date)::text
    || '-' || LPAD(nextval('private.invoice_number_seq')::text, 6, '0');
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_generate_invoice_number
BEFORE INSERT ON private.invoices
FOR EACH ROW EXECUTE FUNCTION private.generate_invoice_number();

-- Assigns the official receipt number when a payment is recorded.
CREATE OR REPLACE FUNCTION private.generate_receipt_number()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.receipt_number := 'RCT-' || EXTRACT(YEAR FROM NEW.payment_date)::text
    || '-' || LPAD(nextval('private.receipt_number_seq')::text, 6, '0');
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_generate_receipt_number
BEFORE INSERT ON private.invoice_payments
FOR EACH ROW EXECUTE FUNCTION private.generate_receipt_number();

-- Keeps invoices.amount_paid / ewt_amount / status in sync after a payment.
-- SECURITY DEFINER so the aggregate + status write are not silently filtered
-- by the caller's RLS visibility (a role could hold invoices.edit without
-- invoices.view); the function only performs system bookkeeping, and the
-- pinned search_path keeps it advisor-clean.
CREATE OR REPLACE FUNCTION private.update_invoice_on_payment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_total_paid numeric;
  v_total_ewt numeric;
  v_invoice_total numeric;
  v_new_status private.invoice_status;
  v_current_status private.invoice_status;
BEGIN
  SELECT COALESCE(SUM(amount), 0), COALESCE(SUM(ewt_amount), 0)
    INTO v_total_paid, v_total_ewt
    FROM private.invoice_payments
    WHERE invoice_id = NEW.invoice_id;

  SELECT total_amount, status
    INTO v_invoice_total, v_current_status
    FROM private.invoices
    WHERE invoice_id = NEW.invoice_id;

  IF (v_total_paid + v_total_ewt) >= v_invoice_total THEN
    v_new_status := 'Paid';
  ELSIF v_total_paid > 0 THEN
    v_new_status := 'Partially Paid';
  ELSE
    v_new_status := v_current_status;
  END IF;

  UPDATE private.invoices
    SET amount_paid = v_total_paid,
        ewt_amount = v_total_ewt,
        status = v_new_status,
        updated_at = now()
    WHERE invoice_id = NEW.invoice_id;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_update_invoice_on_payment
AFTER INSERT ON private.invoice_payments
FOR EACH ROW EXECUTE FUNCTION private.update_invoice_on_payment();
