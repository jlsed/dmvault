-- Migration: Timeline module — task assignees + due dates, last-modified tracking
-- on ip_applications, and the list_user_names two-tier RPC.
-- DMVault hardening:
--   * FK columns with explicit ON DELETE behavior (SET NULL — history survives user archival)
--   * trigger keeps the previous actor for service-role writes (auth.uid() is null there)
--   * api.ip_applications recreated via CREATE OR REPLACE (column appended — grants persist)
--   * two-tier RPC (lint-0029 pattern): DEFINER impl in private + INVOKER api wrapper,
--     both pinned search_path = '', guarded by applications.view

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. application_tasks: assignee + sub-task due date
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE private.application_tasks
  ADD COLUMN assigned_to uuid REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  ADD COLUMN due_date    date;

CREATE INDEX idx_application_tasks_assigned ON private.application_tasks(assigned_to)
  WHERE assigned_to IS NOT NULL;
CREATE INDEX idx_application_tasks_due ON private.application_tasks(due_date)
  WHERE due_date IS NOT NULL;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. ip_applications.last_modified_by — WHO touched the card last (issue 4)
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE private.ip_applications
  ADD COLUMN last_modified_by uuid REFERENCES private.user_profiles(user_id) ON DELETE SET NULL;

-- All app-layer writes go through the RLS session client, so auth.uid() is the
-- real staff user. Service-role writes (cron/system) leave the previous actor intact.
CREATE FUNCTION private.set_last_modified_by()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.last_modified_by := coalesce((SELECT auth.uid()), OLD.last_modified_by);
  RETURN NEW;
END;
$$;

CREATE TRIGGER ip_applications_set_last_modified_by
  BEFORE UPDATE ON private.ip_applications
  FOR EACH ROW
  EXECUTE FUNCTION private.set_last_modified_by();

-- Recreate the api view with the new column appended at the end
-- (CREATE OR REPLACE keeps existing GRANTs; explicit column list required).
CREATE OR REPLACE VIEW api.ip_applications
  WITH (security_invoker = on) AS
  SELECT application_id, application_number, client_id, title_of_invention,
         type_of_invention_id, pre_protection_status_id, type_of_office_action_id,
         status, filling_date, ipophil_link, fees, deadline, mailing_date,
         publication_date, inventor_names, contact_details, link_to_folder,
         remarks, team_assigned, is_archived, archived_at, created_at, updated_at,
         last_modified_by
  FROM private.ip_applications
  WHERE is_archived = false;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. api.list_user_names(p_ids) — RLS-safe staff name directory
-- ══════════════════════════════════════════════════════════════════════════════
-- Why: api.user_profiles is gated behind users.view, which team/paralegal roles
-- do NOT hold — embedding user_profiles for assignee / last-modified names would
-- silently return null (same bug class as the forms notification fan-out).
-- This returns ONLY display-safe columns (names + role + active flag) for
-- collaboration UI, guarded by applications.view. p_ids NULL = all users.

CREATE FUNCTION private.list_user_names_impl(p_ids uuid[] DEFAULT NULL)
RETURNS TABLE (
  user_id     uuid,
  first_name  text,
  middle_name text,
  last_name   text,
  role        text,
  is_active   boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'applications.view') THEN
    RAISE EXCEPTION 'access denied: missing applications.view' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT p.user_id, p.first_name, p.middle_name, p.last_name, p.role, p.is_active
  FROM private.user_profiles p
  WHERE p_ids IS NULL OR p.user_id = ANY(p_ids)
  ORDER BY p.first_name, p.last_name;
END;
$$;

REVOKE ALL ON FUNCTION private.list_user_names_impl(uuid[]) FROM PUBLIC;
-- The INVOKER wrapper executes the impl AS the caller, so authenticated needs
-- EXECUTE here; the internal has_permission guard remains the enforcement point.
GRANT EXECUTE ON FUNCTION private.list_user_names_impl(uuid[]) TO authenticated;

CREATE FUNCTION api.list_user_names(p_ids uuid[] DEFAULT NULL)
RETURNS TABLE (
  user_id     uuid,
  first_name  text,
  middle_name text,
  last_name   text,
  role        text,
  is_active   boolean
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_user_names_impl(p_ids);
$$;

REVOKE ALL ON FUNCTION api.list_user_names(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.list_user_names(uuid[]) TO authenticated;
