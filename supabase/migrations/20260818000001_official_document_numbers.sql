-- Migration: User-entered "official" document numbers for invoices + payments.
--
-- DMVault does not run a payment portal — invoices/payments are recorded here
-- after the fact, so the real invoice/receipt is issued elsewhere (BIR-registered
-- booklet or an external payment gateway). These columns let staff record that
-- actual externally-issued number; the UI displays it as the primary reference.
--
-- The auto-generated invoice_number / receipt_number (INV-YYYY-000001 /
-- RCT-YYYY-000001, trg_generate_invoice_number / trg_generate_receipt_number)
-- are kept and continue to be assigned — they are now treated as internal,
-- system-only IDs (immutable, so audit-log text matching stays stable).
--
-- No UNIQUE constraint on the official numbers on purpose: they originate from
-- external systems the user does not control, so duplicates must not hard-fail
-- record-keeping.
--
-- The api views must be REPLACED because Postgres expands SELECT * at view
-- creation time — base-table columns added later do not surface until the view
-- is recreated. CREATE OR REPLACE VIEW preserves ownership, grants, and the
-- security_invoker option, and appending columns at the end is allowed.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. NEW COLUMNS (nullable — existing rows simply have no official number yet)
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE private.invoices
  ADD COLUMN IF NOT EXISTS official_invoice_number text;

ALTER TABLE private.invoice_payments
  ADD COLUMN IF NOT EXISTS official_receipt_number text;

COMMENT ON COLUMN private.invoices.official_invoice_number IS
  'Externally-issued invoice number entered by staff (the real BIR/portal ID). Primary display number; invoice_number remains the internal system ID.';
COMMENT ON COLUMN private.invoice_payments.official_receipt_number IS
  'Externally-issued receipt number entered by staff (the real OR/portal ID). Primary display number; receipt_number remains the internal system ID.';

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. REFRESH API VIEWS so PostgREST exposes the new columns
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE VIEW api.invoices WITH (security_invoker = on) AS
SELECT * FROM private.invoices;

CREATE OR REPLACE VIEW api.invoice_payments WITH (security_invoker = on) AS
SELECT * FROM private.invoice_payments;
