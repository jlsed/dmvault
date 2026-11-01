-- Migration: Cover the file_integrity_findings foreign keys
-- Applied 2026-11-01
--
-- The performance advisor flags the three actor/scan FKs added by
-- 20261101000001. The lookup paths are small today, but the covering indexes
-- keep the advisor clean and avoid a sequential scan as the resolved history
-- grows.

CREATE INDEX IF NOT EXISTS idx_file_integrity_findings_latest_scan
  ON private.file_integrity_findings(latest_scan_id);

CREATE INDEX IF NOT EXISTS idx_file_integrity_findings_quarantined_by
  ON private.file_integrity_findings(quarantined_by);

CREATE INDEX IF NOT EXISTS idx_file_integrity_findings_resolved_by
  ON private.file_integrity_findings(resolved_by);
