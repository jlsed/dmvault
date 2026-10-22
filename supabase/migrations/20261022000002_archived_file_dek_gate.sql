-- Migration: archived users cannot use file-DEK relationship clauses.
--
-- The 2026-10-22 access gate made `private.has_permission()` reject inactive
-- profiles, which closes every file/Storage policy that starts with a
-- permission check. Two SECURITY DEFINER helpers used by `private.file_dek`
-- have no permission conjunct of their own:
--
--   * is_file_uploader(file_id, user_id) - used by file_dek_select and
--     file_dek_insert. An archived uploader could still insert a wrapped DEK
--     for an accomplice (the accomplice then passes can_access_file and the
--     storage policies), so this must reject an inactive caller.
--   * has_file_dek(file_id, user_id) - used by can_access_file. An archived
--     recipient should not count as having an envelope grant.
--
-- Both stay SECURITY DEFINER (the file_metadata <-> file_dek policy recursion
-- still needs it) and are pinned to an empty search_path. The own-row
-- `user_id = auth.uid()` clause in file_dek_select is intentionally left
-- alone: an archived user may read their own wrapped key, which is useless
-- without the ciphertext (storage reads are permission-gated).

CREATE OR REPLACE FUNCTION private.is_file_uploader(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM private.file_metadata fm
      JOIN private.user_profiles up ON up.user_id = p_user_id
     WHERE fm.file_id = p_file_id
       AND fm.uploader_id = p_user_id
       AND up.is_active
  );
$$;

REVOKE ALL ON FUNCTION private.is_file_uploader(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_file_uploader(uuid, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION private.has_file_dek(p_file_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM private.file_dek d
      JOIN private.user_profiles up ON up.user_id = p_user_id
     WHERE d.file_id = p_file_id
       AND d.user_id = p_user_id
       AND up.is_active
  );
$$;

REVOKE ALL ON FUNCTION private.has_file_dek(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_file_dek(uuid, uuid) TO authenticated;
