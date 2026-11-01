-- Migration: Share-recipient access directory
-- Applied 2026-11-01
--
-- The share dialogs annotate recipients who already hold a DEK grant for the
-- file(s) being shared. `file_dek_select` RLS only exposes every grant to the
-- uploader or a System Admin, so team members with `files.share` could not see
-- existing grants and only discovered duplicates after the insert failed.
--
-- This RPC grants exactly the authority the `file_dek_insert` policy requires
-- (`files.share` + `can_write_file`) and returns user ids only - no names,
-- emails, or ciphertext. Callers who are not allowed to share a file get no
-- rows for it.

CREATE OR REPLACE FUNCTION private.list_file_share_access_impl(p_file_ids uuid[])
RETURNS TABLE (
  file_id uuid,
  user_id uuid
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT d.file_id, d.user_id
  FROM private.file_dek d
  WHERE d.file_id = ANY (p_file_ids)
    AND private.has_permission((SELECT auth.uid()), 'files.share')
    AND private.can_write_file(d.file_id, (SELECT auth.uid()));
$$;

REVOKE ALL ON FUNCTION private.list_file_share_access_impl(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.list_file_share_access_impl(uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION api.list_file_share_access(p_file_ids uuid[])
RETURNS TABLE (
  file_id uuid,
  user_id uuid
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_file_share_access_impl(p_file_ids);
$$;

REVOKE ALL ON FUNCTION api.list_file_share_access(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_file_share_access(uuid[]) TO authenticated;
