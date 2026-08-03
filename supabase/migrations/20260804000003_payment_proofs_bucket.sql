-- Migration: Private storage bucket for invoice payment proof images.
--
-- Parity with the legacy system's receipts storage, hardened to DMVault
-- standards: a dedicated PRIVATE bucket (signed-URL-only reads, zero public
-- access) with storage RLS policies gated by the invoices permission keys.
-- Proofs are NOT zero-knowledge encrypted (user decision 2026-08-03): they are
-- operational receipts that any authorized finance staff must be able to view
-- and download instantly without a vault unlock or per-user DEK shares.
--
-- Object path convention: "{invoice_id}/{file_uuid}.{ext}" — the invoice
-- segment lets staff (and future cleanup jobs) locate all proofs for one
-- invoice. Blobs are immutable: no UPDATE/DELETE policy — a corrected payment
-- uploads a NEW proof image, preserving the audit trail.

-- ══════════════════════════════════════════════════════════════════════════════
-- BUCKET
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO storage.buckets (id, name, public)
VALUES ('payment-proofs', 'payment-proofs', false)
ON CONFLICT (id) DO NOTHING;

-- ══════════════════════════════════════════════════════════════════════════════
-- OBJECT POLICIES
-- ══════════════════════════════════════════════════════════════════════════════

-- Reads (signed-URL creation + download): anyone who can view invoices.
CREATE POLICY "payment_proofs_select" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'payment-proofs'
    AND name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.[A-Za-z0-9]+$'
    AND private.has_permission((SELECT auth.uid()), 'invoices.view')
  );

-- Uploads: only users who can record payments (invoices.edit).
CREATE POLICY "payment_proofs_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'payment-proofs'
    AND name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.[A-Za-z0-9]+$'
    AND private.has_permission((SELECT auth.uid()), 'invoices.edit')
  );

-- No UPDATE or DELETE policy: proofs are immutable once uploaded.
