-- Migration: allow the service-role scanner to prune scan history through the
-- api view (scripts/integrity-scan.mjs deletes runs older than 90 days at the
-- end of each scan; per-file results cascade via the scan_id FK).

GRANT DELETE ON api.file_integrity_scans TO service_role;
