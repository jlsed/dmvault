-- Migration: Restrict uploaded file extensions and MIME types to prevent XSS
-- Applied 2026-11-15
--
-- Enforces the file-type allowlist at the database and Storage boundary so
-- direct PostgREST / Storage API callers cannot bypass client-side checks to
-- register or upload active/scriptable files (.svg, .html, .xml, .js, etc.).

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. PAYMENT PROOFS BUCKET & RLS POLICIES (raster images only)
-- ══════════════════════════════════════════════════════════════════════════════

UPDATE storage.buckets
SET allowed_mime_types = ARRAY['image/png', 'image/jpeg', 'image/webp']
WHERE id = 'payment-proofs';

DROP POLICY IF EXISTS "payment_proofs_select" ON storage.objects;
CREATE POLICY "payment_proofs_select" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'payment-proofs'
    AND name ~* '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpe?g|webp)$'
    AND private.has_permission((SELECT auth.uid()), 'invoices.view')
  );

DROP POLICY IF EXISTS "payment_proofs_insert" ON storage.objects;
CREATE POLICY "payment_proofs_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'payment-proofs'
    AND name ~* '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpe?g|webp)$'
    AND private.has_permission((SELECT auth.uid()), 'invoices.edit')
  );

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. APPLICATION VAULT METADATA CONSTRAINTS
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE private.file_metadata
  DROP CONSTRAINT IF EXISTS file_metadata_allowed_extension_chk,
  ADD CONSTRAINT file_metadata_allowed_extension_chk CHECK (
    file_name ~* '^[^<>]+\.(pdf|doc|docx|xls|xlsx|ppt|pptx|txt|rtf|csv|odt|ods|png|jpg|jpeg|gif|tif|tiff|bmp|webp|zip)$'
  );

ALTER TABLE private.file_metadata
  DROP CONSTRAINT IF EXISTS file_metadata_allowed_mime_chk,
  ADD CONSTRAINT file_metadata_allowed_mime_chk CHECK (
    lower(btrim(split_part(mime_type, ';', 1))) IN (
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'text/plain',
      'application/rtf',
      'text/rtf',
      'text/csv',
      'application/csv',
      'application/vnd.oasis.opendocument.text',
      'application/vnd.oasis.opendocument.spreadsheet',
      'image/png',
      'image/jpeg',
      'image/jpg',
      'image/gif',
      'image/tiff',
      'image/bmp',
      'image/x-ms-bmp',
      'image/webp',
      'application/zip',
      'application/x-zip-compressed',
      'application/octet-stream'
    )
  );
