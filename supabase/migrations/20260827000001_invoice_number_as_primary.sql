-- Migration: Make invoice_number / receipt_number the user-entered "official"
-- document numbers, and remove the auto-generated system IDs entirely.
--
-- Prior state (20260818000001) kept two parallel numbers per record:
--   * invoice_number / receipt_number: auto-generated system IDs (INV-YYYY-...,
--     RCT-YYYY-...) via trg_generate_invoice_number / trg_generate_receipt_number.
--   * official_invoice_number / official_receipt_number: the real number the
--     staff member enters from the BIR booklet / payment portal.
--
-- Now the real number is the only number. Staff enter it directly into
-- invoice_number / receipt_number (required), so the generation triggers,
-- trigger functions, and sequences are no longer needed and are dropped.
-- invoice_number keeps its existing UNIQUE constraint (the app surfaces a
-- friendly "already exists" error on 23505). receipt_number was never unique
-- and stays that way (external systems own those series).
--
-- Any official numbers already recorded are copied into the primary columns
-- first so nothing is lost (only when the primary column is empty).

-- -----------------------------------------------------------------------------
-- 0. DROP the api views first: they SELECT * and would otherwise pin the
--    official_* columns, blocking the ALTER TABLE ... DROP COLUMN below.
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.invoice_payments;
DROP VIEW IF EXISTS api.invoices;

-- -----------------------------------------------------------------------------
-- 1. BACKFILL: preserve any already-entered official numbers.
-- -----------------------------------------------------------------------------

UPDATE private.invoices
   SET invoice_number = official_invoice_number
 WHERE official_invoice_number IS NOT NULL
   AND official_invoice_number <> ''
   AND (invoice_number IS NULL OR invoice_number = '');

UPDATE private.invoice_payments
   SET receipt_number = official_receipt_number
 WHERE official_receipt_number IS NOT NULL
   AND official_receipt_number <> ''
   AND (receipt_number IS NULL OR receipt_number = '');

-- -----------------------------------------------------------------------------
-- 2. DROP the now-redundant official_* columns.
-- -----------------------------------------------------------------------------

ALTER TABLE private.invoices
  DROP COLUMN IF EXISTS official_invoice_number;

ALTER TABLE private.invoice_payments
  DROP COLUMN IF EXISTS official_receipt_number;

-- -----------------------------------------------------------------------------
-- 3. DROP the auto-numbering machinery (triggers -> functions -> sequences).
-- -----------------------------------------------------------------------------

DROP TRIGGER IF EXISTS trg_generate_invoice_number ON private.invoices;
DROP TRIGGER IF EXISTS trg_generate_receipt_number ON private.invoice_payments;

DROP FUNCTION IF EXISTS private.generate_invoice_number();
DROP FUNCTION IF EXISTS private.generate_receipt_number();

DROP SEQUENCE IF EXISTS private.invoice_number_seq;
DROP SEQUENCE IF EXISTS private.receipt_number_seq;

-- -----------------------------------------------------------------------------
-- 4. RECREATE the api views (without the dropped columns) and re-grant.
-- -----------------------------------------------------------------------------

CREATE OR REPLACE VIEW api.invoices WITH (security_invoker = on) AS
SELECT * FROM private.invoices;

CREATE OR REPLACE VIEW api.invoice_payments WITH (security_invoker = on) AS
SELECT * FROM private.invoice_payments;

GRANT SELECT, INSERT, UPDATE ON api.invoices TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON api.invoice_payments TO authenticated, service_role;
