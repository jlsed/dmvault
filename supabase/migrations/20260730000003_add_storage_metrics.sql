-- Migration: Add api.get_storage_metrics() RPC to aggregate active file storage metrics
--
-- Calculates total size in bytes and total active file count from private.file_metadata.
-- SECURITY DEFINER with search_path pinned to private, storage, public.

CREATE OR REPLACE FUNCTION api.get_storage_metrics()
RETURNS json
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, storage, public
AS $$
  SELECT json_build_object(
    'storage_size_bytes', COALESCE(SUM(size), 0),
    'total_files_count', COUNT(*)
  )
  FROM private.file_metadata
  WHERE is_archived = false;
$$;

REVOKE ALL ON FUNCTION api.get_storage_metrics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_storage_metrics() TO authenticated, service_role;
