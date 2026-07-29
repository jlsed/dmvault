-- Migration: covering index for file_ledger.uploader_id FK (advisor lint 0001).

CREATE INDEX idx_file_ledger_uploader ON private.file_ledger(uploader_id);
