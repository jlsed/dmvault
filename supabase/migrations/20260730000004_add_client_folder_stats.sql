-- Migration: api.get_client_folder_stats() — Aggregates file count, application count, and storage used per client profile
--
-- Returns per-client folder statistics for all unarchived clients.
-- SECURITY DEFINER with search_path pinned to private, public.

CREATE OR REPLACE FUNCTION api.get_client_folder_stats()
RETURNS TABLE (
  client_id uuid,
  applications_count bigint,
  files_count bigint,
  storage_used_bytes bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT
    c.client_id,
    COUNT(DISTINCT a.application_id)::bigint AS applications_count,
    COUNT(f.file_id)::bigint AS files_count,
    COALESCE(SUM(f.size), 0)::bigint AS storage_used_bytes
  FROM private.client_profiles c
  LEFT JOIN private.ip_applications a ON a.client_id = c.client_id AND a.is_archived = false
  LEFT JOIN private.file_metadata f ON f.application_id = a.application_id AND f.is_archived = false
  WHERE c.is_archived = false
  GROUP BY c.client_id;
$$;

REVOKE ALL ON FUNCTION api.get_client_folder_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_client_folder_stats() TO authenticated, service_role;
