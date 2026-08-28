-- Migration: Permanent user deletion (archived accounts only).
--
-- Deleting a staff account must NOT erase the work that account did in the
-- system. The account's own data (profile, encryption keys, permission
-- grants, notification queue, 2FA codes) is removed via the existing
-- ON DELETE CASCADE chain from auth.users → user_profiles, while the rows
-- the user AUTHORED (files, ledger blocks, invoices, payments, tasks) survive.
--
-- Those five author columns are currently NOT NULL + ON DELETE RESTRICT, so a
-- hard delete would be blocked. This migration:
--   1. Adds a nullable "name snapshot" column to each, so attribution is
--      preserved even after the author's profile is gone.
--   2. Flips the five FKs to ON DELETE SET NULL (author id clears, name stays).
--   3. Adds a BEFORE DELETE trigger on user_profiles that stamps the deleted
--      user's display name onto any rows still pointing at them, before the
--      FK SET NULL action fires. This runs regardless of which path triggers
--      the delete (GoTrue cascade included).
--   4. Seeds a `users.delete` permission (System Admin + User Admin), distinct
--      from `users.archive` so the two are independently revocable.
--
-- NOTE: surfacing the new *_name columns in the files/invoice/task/payment
-- views is a separate, follow-up change.

-- -----------------------------------------------------------------------------
-- 1. Name snapshot columns
-- -----------------------------------------------------------------------------

ALTER TABLE private.file_metadata
  ADD COLUMN uploader_name text;

ALTER TABLE private.file_ledger
  ADD COLUMN uploader_name text;

ALTER TABLE private.application_tasks
  ADD COLUMN created_by_name text;

ALTER TABLE private.invoices
  ADD COLUMN created_by_name text;

ALTER TABLE private.invoice_payments
  ADD COLUMN recorded_by_name text;

-- -----------------------------------------------------------------------------
-- 2. Unblock deletion: RESTRICT -> SET NULL on the five author FKs
-- -----------------------------------------------------------------------------
-- The inline FKs were created without explicit names, so Postgres named them
-- <table>_<column>_fkey.

ALTER TABLE private.file_metadata
  DROP CONSTRAINT IF EXISTS file_metadata_uploader_id_fkey,
  ALTER COLUMN uploader_id DROP NOT NULL,
  ADD CONSTRAINT file_metadata_uploader_id_fkey
    FOREIGN KEY (uploader_id) REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

ALTER TABLE private.file_ledger
  DROP CONSTRAINT IF EXISTS file_ledger_uploader_id_fkey,
  ALTER COLUMN uploader_id DROP NOT NULL,
  ADD CONSTRAINT file_ledger_uploader_id_fkey
    FOREIGN KEY (uploader_id) REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

ALTER TABLE private.application_tasks
  DROP CONSTRAINT IF EXISTS application_tasks_created_by_fkey,
  ALTER COLUMN created_by DROP NOT NULL,
  ADD CONSTRAINT application_tasks_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

ALTER TABLE private.invoices
  DROP CONSTRAINT IF EXISTS invoices_created_by_fkey,
  ALTER COLUMN created_by DROP NOT NULL,
  ADD CONSTRAINT invoices_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

ALTER TABLE private.invoice_payments
  DROP CONSTRAINT IF EXISTS invoice_payments_recorded_by_fkey,
  ALTER COLUMN recorded_by DROP NOT NULL,
  ADD CONSTRAINT invoice_payments_recorded_by_fkey
    FOREIGN KEY (recorded_by) REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

-- -----------------------------------------------------------------------------
-- 3. Snapshot trigger
-- -----------------------------------------------------------------------------
-- SECURITY DEFINER + pinned search_path: the delete may originate from the
-- GoTrue cascade (service_role), but this must keep working under any caller.

CREATE FUNCTION private.snapshot_deleted_user_name()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_name text;
BEGIN
  v_name := nullif(
    btrim(concat_ws(
      ' ',
      nullif(btrim(OLD.first_name), ''),
      nullif(btrim(OLD.middle_name), ''),
      nullif(btrim(OLD.last_name), '')
    )),
    ''
  );

  IF v_name IS NULL THEN
    v_name := 'Deleted User';
  END IF;

  UPDATE private.file_metadata
     SET uploader_name = v_name
   WHERE uploader_id = OLD.user_id
     AND uploader_name IS NULL;

  UPDATE private.file_ledger
     SET uploader_name = v_name
   WHERE uploader_id = OLD.user_id
     AND uploader_name IS NULL;

  UPDATE private.application_tasks
     SET created_by_name = v_name
   WHERE created_by = OLD.user_id
     AND created_by_name IS NULL;

  UPDATE private.invoices
     SET created_by_name = v_name
   WHERE created_by = OLD.user_id
     AND created_by_name IS NULL;

  UPDATE private.invoice_payments
     SET recorded_by_name = v_name
   WHERE recorded_by = OLD.user_id
     AND recorded_by_name IS NULL;

  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION private.snapshot_deleted_user_name() FROM PUBLIC, anon;

CREATE TRIGGER user_profiles_snapshot_deleted_name
  BEFORE DELETE ON private.user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION private.snapshot_deleted_user_name();

-- -----------------------------------------------------------------------------
-- 4. users.delete permission
-- -----------------------------------------------------------------------------

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES
  ('users.delete', 'Delete Users', 'Permanently delete archived user accounts.', 'Users', 704)
ON CONFLICT (key) DO NOTHING;

SELECT private._seed_role_perm('System Admin', 'users.delete');
SELECT private._seed_role_perm('User Admin', 'users.delete');
