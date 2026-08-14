-- Migration: Filing-date integrity for ip_applications
--
-- Gap: the Monthly Filing Report (api.get_report_filings) and every other
-- filing-date consumer (dashboard cases list, prosecution timeline, client
-- filings card) key off private.ip_applications.filling_date, but nothing
-- populated that column unless the editor explicitly typed a date into the
-- detail form. Applications that were filed (application_number assigned by
-- IPOPHL, or status advanced to 'Filing' or beyond) kept filling_date = NULL,
-- so the report's Total Filings never moved when applications were filed
-- inside the selected period; the only date those rows carried was created_at
-- (the intake date), which is not the filing month.
--
-- Fix, two parts:
--   1. BEFORE INSERT OR UPDATE trigger: a row that evidences filing
--      (application_number present, or status at/past 'Filing') must always
--      carry a filing date; when the writer omits it, default to the write day.
--   2. One-time backfill for already-filed rows: filling_date := updated_at.
--      updated_at is the best available proxy for the filing moment, whereas created_at
--      is the intake date, while updated_at tracks the last filing-related edit
--      (e.g. the application_number assignment).
--
-- Notes:
--   * The trigger re-defaults filling_date to CURRENT_DATE if a filed row is
--     written with it cleared; filing date cannot be lost once evidenced.
--   * Un-filed rows (Client Intake / Drafting with no application_number) are
--     untouched, so intake pipelines never appear in filing reports.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. DEFAULT-ON-WRITE TRIGGER
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.ip_applications_default_filling_date()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  -- The enum compares fine against unknown-typed literals, so no
  -- schema-qualified cast is needed despite search_path = ''.
  IF NEW.filling_date IS NULL
     AND (
       NEW.application_number IS NOT NULL
       OR NEW.status IN ('Filing', 'Examination', 'Publication', 'Grant', 'Completed')
     ) THEN
    NEW.filling_date := CURRENT_DATE;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER ip_applications_default_filling_date
  BEFORE INSERT OR UPDATE ON private.ip_applications
  FOR EACH ROW
  EXECUTE FUNCTION private.ip_applications_default_filling_date();

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. BACKFILL ALREADY-FILED ROWS
-- ══════════════════════════════════════════════════════════════════════════════
-- The SET clause assigns NEW.filling_date before BEFORE-triggers run, so the
-- trigger above sees a non-null date and does not override the proxy value.

UPDATE private.ip_applications
SET filling_date = updated_at::date
WHERE filling_date IS NULL
  AND (
    application_number IS NOT NULL
    OR status IN ('Filing', 'Examination', 'Publication', 'Grant', 'Completed')
  );
