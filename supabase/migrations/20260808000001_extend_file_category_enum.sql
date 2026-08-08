-- Migration: Extend private.file_category with prosecution-workflow categories.
-- The application-detail overhaul surfaces an "Upload as" picker beside the
-- vault dropzone; formality filings, IPOPHL official actions, and client
-- correspondence are the categories staff reach for most. Purely additive —
-- existing rows and the 'Other' default are untouched.

ALTER TYPE private.file_category ADD VALUE IF NOT EXISTS 'Formality';
ALTER TYPE private.file_category ADD VALUE IF NOT EXISTS 'Official Action';
ALTER TYPE private.file_category ADD VALUE IF NOT EXISTS 'Client Correspondence';
