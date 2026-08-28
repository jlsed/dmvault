-- Migration: Surface user-deletion name snapshots in the api views.
--
-- Follow-up to 20260828000001_user_delete.sql: the five author-name snapshot
-- columns existed in the private tables but were never exposed through the
-- api.* views (three of which used SELECT *, which froze at CREATE time).
-- This rebuilds every affected view with the snapshot column included so
-- PostgREST returns it.  The views are still security_invoker, and the
-- grants are re-issued exactly as before.

-- -----------------------------------------------------------------------------
-- 1. api.file_metadata
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.file_metadata;

CREATE VIEW api.file_metadata
  WITH (security_invoker = on) AS
  SELECT file_id, application_id, uploader_id, uploader_name, file_name,
         mime_type, size, storage_path, original_hash, encrypted_hash,
         file_nonce, current_version, category, is_archived, archived_at,
         created_at, updated_at
  FROM private.file_metadata
  WHERE is_archived = false;

GRANT SELECT ON api.file_metadata TO authenticated, service_role;
GRANT INSERT, UPDATE ON api.file_metadata TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 2. api.file_ledger
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.file_ledger;

CREATE VIEW api.file_ledger
  WITH (security_invoker = on) AS
  SELECT block_id, file_id, sequence, previous_block, hash, uploader_id,
         uploader_name, timestamp_ms, file_hash, created_at
  FROM private.file_ledger;

GRANT SELECT ON api.file_ledger TO authenticated, service_role;
GRANT INSERT ON api.file_ledger TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 3. api.application_tasks
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.application_tasks;

CREATE VIEW api.application_tasks
  WITH (security_invoker = on) AS
  SELECT task_id, application_id, title, description, is_completed,
         completed_by, completed_at, created_by, created_by_name,
         created_at, assigned_to, due_date
  FROM private.application_tasks;

GRANT SELECT ON api.application_tasks TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 4. api.invoices
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.invoices;

CREATE VIEW api.invoices
  WITH (security_invoker = on) AS
  SELECT invoice_id, invoice_number, client_id, application_id, issue_date,
         due_date, status, notes, vatable_sales, vat_amount, vat_exempt_sales,
         zero_rated_sales, total_amount, amount_paid, ewt_amount, created_by,
         created_by_name, created_at, updated_at, official_invoice_number
  FROM private.invoices;

GRANT SELECT ON api.invoices TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 5. api.invoice_payments
-- -----------------------------------------------------------------------------

DROP VIEW IF EXISTS api.invoice_payments;

CREATE VIEW api.invoice_payments
  WITH (security_invoker = on) AS
  SELECT payment_id, invoice_id, receipt_number, amount, payment_date,
         payment_method, ewt_amount, ewt_rate, notes, proof_image_path,
         recorded_by, recorded_by_name, created_at, official_receipt_number
  FROM private.invoice_payments;

GRANT SELECT ON api.invoice_payments TO authenticated, service_role;