-- Migration: Allow security investigators to read quarantined ciphertext
-- Applied 2026-11-01
--
-- The quarantine enforcement added by 20261101000001 blocks normal vault
-- downloads. The investigation modal still needs to download the ciphertext
-- (to hash it) and decrypt it locally when the reviewer holds `security.view`
-- and `files.download`. Without this carve-out, a file could not be examined
-- after it was quarantined.
--
-- Revisions/uploads remain blocked for everyone; only SELECT is widened.

DROP POLICY IF EXISTS "application_files_select" ON storage.objects;

CREATE POLICY "application_files_select" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'application-files'
    AND name ~ '^[0-9a-f-]{36}/[0-9]+$'
    AND private.has_permission((SELECT auth.uid()), 'files.download')
    AND private.can_access_file((string_to_array(name, '/'))[1]::uuid, (SELECT auth.uid()))
    AND (
      NOT private.is_file_quarantined((string_to_array(name, '/'))[1]::uuid)
      OR (
        private.has_permission((SELECT auth.uid()), 'security.view')
        AND private.has_permission((SELECT auth.uid()), 'files.download')
      )
    )
  );
