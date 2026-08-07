-- Fresh password resets rotate the X25519 keypair; the user's wrapped DEKs
-- become permanently undecryptable and are purged by the server-side service
-- client in the /reset-password action. Authenticated users never delete
-- through this view directly — mirrors the archived_* service-delete grant
-- pattern (20260805000001_archive_module.sql).
GRANT DELETE ON api.file_dek TO service_role;
