# DMVault — Security Audit of Previous System (filechain/novault)

Audit performed 2026-07-27 against the live `novault` Supabase project (jmssaxzzkiinggkburfc)
via Supabase MCP advisors + codebase inspection of `C:\filechain`. This document catalogues
every bad practice found so DMVault never repeats them.

## Critical Security Issues (from Supabase Advisors)

### 1. 22 SECURITY DEFINER Views (ERROR)

Every view in the `api` schema was created with SECURITY DEFINER, bypassing RLS entirely:
`api.client_profiles`, `api.ip_applications`, `api.user_profiles`, `api.user_secrets`,
`api.file_metadata`, `api.file_ledger`, `api.invoices`, `api.invoice_line_items`,
`api.notifications`, `api.audit_logs`, `api.application_tasks`, `api.company_settings`,
`api.permissions`, `api.roles`, `api.role_permissions`, `api.user_permissions`,
`api.pre_protection_status`, `api.type_of_office_action`, `api.archived_client_profiles`,
`api.archived_ip_applications`, `api.archived_file_metadata`

**DMVault rule:** ALL views use `WITH (security_invoker = on)`. Zero exceptions.

### 2. auth.users Exposed to Anon (ERROR)

`api.user_profiles` view exposed `auth.users` data to the `anon` (unauthenticated) role.

**DMVault rule:** Never create views over auth.users. Use a SECURITY INVOKER function
returning only `(SELECT auth.uid())`'s row.

### 3. Hardcoded Argon2 Pepper in WASM Binary

`rust/src/lib.rs` `get_paminta()` — pepper compiled into the WASM binary, extractable by
anyone who downloads it.

**DMVault rule:** Pepper is an env-based server secret passed to the WASM module as a
parameter, never compiled into source.

### 4. 10 SECURITY DEFINER Functions Callable by Anon (WARN)

`admin_create_user_profile`, `file_dek_insert`, `file_metadata_insert`, `user_secrets_insert`,
`user_secrets_update`, `get_system_metrics`, `get_storage_metrics`, `get_users_admin`,
`get_recipient_public_keys`, `log_failed_login` — all executable WITHOUT authentication.

**DMVault rule:** `REVOKE ALL FROM PUBLIC` + `GRANT EXECUTE TO authenticated` on every
function, in the same migration that creates it.

### 5. 9 Functions with Mutable search_path (WARN)

`upload_encrypted_file`, `get_system_metrics`, `get_storage_metrics`, `user_secrets_update`,
`log_failed_login`, `generate_invoice_number`, `generate_receipt_number`,
`update_invoice_on_payment`, `update_user_profiles_view` — privilege escalation risk.

**DMVault rule:** Every SECURITY DEFINER function has `SET search_path = private, public`.

### 6. 20+ Permissive RLS Policies USING(true) (WARN)

Tables with effectively no row-level security: `application_tasks`, `audit_logs`,
`client_profiles`, `company_settings`, `file_ledger`, `invoice_line_items`,
`invoice_payments`, `invoices`, `ip_applications`, `notifications`, `user_profiles`.

**DMVault rule:** Zero `USING (true)` / `WITH CHECK (true)` policies. Every policy has an
ownership or permission predicate + `TO authenticated` clause.

### 7. file_ledger Open to All Users (WARN)

`Enable read access for all users` policy with `USING (true)` for ALL commands — the
"immutable" file integrity ledger was readable AND writable by anyone.

**DMVault rule:** file_ledger is append-only: INSERT policy for authenticated uploaders,
SELECT for permission holders, NO UPDATE/DELETE policies.

### 8. user_profiles Readable by All Authenticated (WARN)

`Enable read access for all users` — any staff member could read all other users' profiles.

**DMVault rule:** Profile reads restricted by permission checks.

### 9. Leaked Password Protection Disabled (WARN)

Supabase Auth not checking against HaveIBeenPwned.

**DMVault rule:** Enable leaked password protection in Auth settings during project setup.

### 10. audit_logs Insertable by Anon (WARN)

`Anon can insert audit logs` — unauthenticated users could write arbitrary audit entries.

**DMVault rule:** audit_logs INSERT requires `actor_id = (SELECT auth.uid())`.

## Architecture & Data Integrity Issues

### 11. Iterative Permission Patching

15 migrations, many named `fix_service_role_permissions`, `grant_service_role_select_*` —
permissions bolted on after the fact.

**DMVault rule:** Grants bundled in the same migration as the objects they apply to.

### 12. Missing ON DELETE Behavior on FKs

`ip_applications.client_id`, `invoices.client_id`, `file_metadata.uploader_id` — orphaned
records possible.

**DMVault rule:** Every FK declares explicit `ON DELETE` behavior (RESTRICT/CASCADE/SET NULL).

### 13. Text Status Fields Without Enums

`file_metadata.status` is `text` with default `'active'` — no validation.

**DMVault rule:** Status fields are PostgreSQL ENUMs.

### 14. Unstructured Array Columns

`contact_details` and `inventor_names` as `text[]` — can't validate or index properly.

**DMVault rule:** Use `JSONB` with GIN indexes for structured multi-value data.

### 15. Missing Indexes

`notifications(user_id, is_read)` — 204 rows unindexed; `audit_logs(timestamp, event_type)`
— 437 rows unindexed.

**DMVault rule:** Indexes on all RLS policy columns + frequent filter columns, created with
the table.

### 16. role as Plain Text

`user_profiles.role` is `text`, not an FK to `roles.name`.

**DMVault rule:** FK to roles table for referential integrity.

## Frontend Structural Issues

### 17. God Pages & Components (own rules, never enforced)

Filechain's instructions say "keep +page.svelte clean" and "extract logic into companion
.svelte.ts files" — the codebase has pages up to **33.8 KB** and exactly **ONE** app-level
`.svelte.ts` file in the entire project. Largest offenders: `+page.svelte` (33.8 KB, 25 KB,
22.2 KB), `ClientProfileStep.svelte` (20.7 KB), `ApplicationDetails.svelte` (19.5 KB),
`ShareAllFilesDialog.svelte` (19.2 KB).

**DMVault rule:** Size budgets enforced in review — pages ≤150 lines, components ≤300 lines.
Companion `page.svelte.ts` is created from the start for stateful pages, not retrofitted.

### 18. Component Taxonomy Chaos

`components/admin/` mixes three organizational schemes: by-route (`client/`, `files/`),
by-feature (`charts/`), and name-duplication (`patenting-client/` duplicating route
`client/`). A dead empty `home/` directory was never deleted.

**DMVault rule:** Feature-colocation. `$lib/features/<domain>/components/` — one concept,
one name, one location. Dead code deleted on sight.

### 19. Utils Folder With No Boundaries

Seven overlapping files: `file.ts`, `file-upload.ts`, `file-decrypt.ts`, `file-integrity.ts`,
`file-revision.ts`, `chain-integrity.ts`, `crypto.ts` — unclear where any file function lives.

**DMVault rule:** `utils/` holds generic helpers only (formatters, `cn`). Domain logic lives
in its feature folder (`features/files/crypto/`). If a util imports a domain type, it's in
the wrong place.

### 20. God Type File

`types/DatabaseTypes.ts` (345 lines) contains every entity schema in the system — a
merge-conflict factory and hidden dependency magnet.

**DMVault rule:** Types colocated per feature (`features/clients/types.ts`). Base DB types
generated via `supabase gen types typescript` into `types/database.generated.ts`.

### 21. Server-Only Code Unguarded

`$lib/services/supabase/admin.ts` (service-role client) sat next to browser code — nothing
prevented importing it into a browser bundle.

**DMVault rule:** All server-only code in `$lib/server/` — SvelteKit fails the build if
browser code imports it. Structural enforcement, not convention.

### 22. Raw Private Keys and DEKs Exposed Across WASM-JS Boundary

In `filechain`, `masterkey_decryptor.rs` exported getters (`private_key()`, `private_key_hex()`) returning decrypted X25519 private keys directly into JavaScript memory. Because JavaScript heap memory (V8) cannot be zeroized or securely wiped, sensitive keys lingered in RAM and were vulnerable to XSS / DOM script inspection.

**DMVault rule:** Keys NEVER pass unencrypted into JavaScript memory. Decrypted master keys and DEKs must remain strictly encapsulated inside WASM linear memory with `zeroize` on drop. The frontend receives only opaque vault session handles or completed ciphertexts/plaintexts, with an explicit `lock_vault()` / WASM memory wiping export called on logout.

## Root Cause Summary

Filechain's fundamental mistake: it treated the `api` schema as a security boundary but
implemented it with SECURITY DEFINER everything — which **negates** the boundary. RLS on
`public` tables became decoration because views bypassed it. The `api` schema became a
privilege-escalation layer instead of a protection layer.

DMVault's `private` + `api` design makes this class of error structurally impossible:
`private` is unreachable via PostgREST, and SECURITY INVOKER views can never bypass RLS.

## Post-Launch Incidents & Rule Refinements

### 2026-07-28 — Privileged Functions Granted to `authenticated` (WARN, fixed)

Advisor lint 0029 flagged `api.admin_create_user_profile` and `api.log_failed_login` as
SECURITY DEFINER functions executable by any signed-in user. Impact was worse than the
lint level suggested:

- `admin_create_user_profile` had **no authorization check** — any authenticated user
  could overwrite ANY user's profile, including `role = 'System Admin'` (full privilege
  escalation). It was not called from app code at all.
- `log_failed_login` was grant-mismatched: granted to `authenticated` but called
  pre-authentication (anon), so it silently failed in production — while signed-in
  users could use it to forge audit entries.

**Fix (migration `20260728000001_lock_down_privileged_functions`):**
`admin_create_user_profile` → SECURITY INVOKER (RLS becomes the failure-mode safety net);
`log_failed_login` → kept SECURITY DEFINER (must read `auth.users`, which service_role
cannot) but hardened with `search_path = ''` + fully qualified names + input length caps.
Both revoked from PUBLIC/anon/authenticated, granted to `service_role` only. Login action
now calls the RPC via a server-only service client (`$lib/server/supabase/admin.ts`).

**Refined rule #4:** `GRANT EXECUTE TO authenticated` is the default ONLY for functions
a signed-in user legitimately calls. Functions that act on OTHER users' rows, touch
`auth.*`, or run outside a user session are granted to `service_role` EXCLUSIVELY and
called server-side via the secret-key client. SECURITY DEFINER requires written
justification in the migration + `search_path = ''` with fully qualified identifiers;
prefer SECURITY INVOKER whenever the caller's own privileges suffice.

### 2026-07-30 — Cleared Advisor Lint 0029 via Two-Tier Private Implementation Pattern (WARN, resolved)

Supabase Security Advisor flagged 5 `api.*` functions as `SECURITY DEFINER` executable by `authenticated`: `get_my_permissions`, `get_team_roles`, `list_key_directory`, `get_client_folder_stats`, and `get_storage_metrics`.

**Investigation & Hardening:**
1. `api.get_client_folder_stats` and `api.get_storage_metrics` lacked explicit authorization guards.
   - **Fix (migration `20260730000005_harden_stats_functions`):** Added explicit `private.has_permission()` checks inside function bodies (`clients.view`/`files.view`/`dashboard.view` for folder stats; `dashboard.view`/`files.view` for storage metrics).
2. To completely clear Supabase Security Advisor warnings (which inspect `api` schema function attributes rather than SQL function bodies):
   - **Fix (migration `20260730000006_clear_advisor_lint_0029`):** Refactored all 5 functions into a two-tier pattern:
     - `private.<fn>_impl()` — `SECURITY DEFINER` in the `private` schema (not exposed via Data API, so zero advisor lints).
     - `api.<fn>()` — `SECURITY INVOKER` thin wrapper in the `api` schema (exposed to PostgREST, zero advisor lints because it is `SECURITY INVOKER`).

**Refined Architecture Pattern:** When an API RPC requires elevated `SECURITY DEFINER` context to query RLS-gated `private` tables, split the function into `private.<fn>_impl()` (`SECURITY DEFINER`) and `api.<fn>()` (`SECURITY INVOKER` wrapper). This retains least-privilege security and internal `has_permission()` authorization guards while keeping the Supabase Security Advisor 100% clean.

### 2026-09-18 — Cleared Advisor Lint 0011 on the Last Three `api.*` Functions (WARN, resolved)

Supabase Security Advisor flagged 3 `api.*` functions as `function_search_path_mutable` (lint 0011):
`get_audit_log_stats`, `get_dashboard_application_stats`, and `get_dashboard_revenue_stats`.

**Root cause (two distinct faults):**

1. `api.get_dashboard_application_stats` / `api.get_dashboard_revenue_stats` came from
   `20260801000002_dashboard_rpc_functions` — that migration pinned only their `private.*_impl`
   halves (`SET search_path = private, public`); the `api.*` SECURITY INVOKER wrappers were
   written with no `SET` clause at all.
2. `api.get_audit_log_stats` **was never in a migration** — it was created directly against the
   database when the `/audit-logs` module shipped, and still carried PUBLIC EXECUTE
   (`=X/postgres`). The `/audit-logs` stat cards call it, so a from-scratch rebuild of the schema
   would have silently lost the RPC.

**Fix (migration `20260918000001_pin_api_function_search_path`):** all three re-created with
`SET search_path = ''` (every object they reference is already fully qualified, so the change is
behaviour-preserving), plus `REVOKE ALL FROM PUBLIC, anon` / `GRANT EXECUTE TO authenticated`. The
same migration reproduces the `get_audit_log_stats` body verbatim from the live catalog, closing
the drift. A DB-wide sweep (`pg_proc` where `search_path` is missing from `proconfig`, schemas
`api` + `private`) confirmed these three were the only remaining unpinned functions.

**Verified:** `proconfig = {search_path=}` on all three, ACL = `postgres` + `authenticated` only,
advisor reports zero 0011 findings, and `api.get_audit_log_stats()` returns live JSON under the
empty search_path. The dashboard wrappers return the intended
`Access denied: missing dashboard.view permission` with a NULL `auth.uid()`, proving
`private.*_impl` still resolves. (Only the knowingly-deferred leaked-password warning remains.)

**Note:** `api.get_audit_log_stats` is deliberately left SECURITY INVOKER — it reads the
`api.audit_logs` security-invoker view, so `private.audit_logs` RLS (`audit_logs.view` OR
`audit_logs_select_own`) stays the enforcement layer and no explicit `has_permission()` guard is
needed, unlike the SECURITY DEFINER audit-log filter impls in `20260917000004`.

**Refined rule #5:** `SET search_path` must be stated on **both** halves of the two-tier pattern —
the `private.<fn>_impl()` DEFINER function *and* the `api.<fn>()` INVOKER wrapper. A wrapper whose
body is fully qualified still lints, because the advisor reads `pg_proc.proconfig`, not the body.

### 2026-10-22 - Archived Accounts Retained a Valid JWT (WARN, fixed)

`private.user_profiles.is_active` only filtered the `api.user_profiles` view. Nothing checked it
in `hooks.server.ts`/`/login`, `private.has_permission()` ignored it, and archiving did not ban
the GoTrue user. An archived account with a working password could sign in (and an existing
session could keep refreshing), then read permission-gated data/Storage directly through
PostgREST with the anon key + its JWT.

**Fix:** app-layer eviction (`hooks.server.ts` + login action + `account-status` helper,
generic 401 + `Archived Account Login Blocked` audit), GoTrue `banned_until` sync on every
status write (`auth-ban` helper), and the `archived_account_access_gate` /
`archived_file_dek_gate` / `archived_audit_insert_gate` migrations (`has_permission` false
for inactive before the System Admin bypass, empty `get_my_permissions`, NULL
`current_user_role`, active-only storage delete / file-DEK helpers / audit insert).

**Refined rule:** an account flag that gates access must be enforced at **all** layers - session
guard, login, Auth server, and RLS - not just the read view. A filtered view is a read
convenience; it is never an authorization boundary. `unavailable` (transport failure) is
`unknown`, not `archived`; fail open and let the other layers decide.

### 2026-11-01 - File-integrity remediation must never rewrite the chain

The daily ciphertext scan detects a swapped/corrupt blob without decrypting it. The resolution
surface (`/system/security`) is constrained so remediation cannot rewrite history:

- Quarantine is a `private.file_integrity_findings.status`; storage SELECT/INSERT, the revision
  RPC and ledger INSERT all consult `private.is_file_quarantined()`. A security reviewer with
  `security.view` + `files.download` retains read access for evidence; revisions/uploads stay
  blocked for everyone.
- Restore replaces only the current version's ciphertext object, revalidates
  version/path/`encrypted_hash` before and after upload, and verifies the uploaded SHA-256.
- The ledger signs `{uploader_id, timestamp_ms, file_hash (plaintext), previous_block}`.
  `encrypted_hash` is **not** an input to any block, so changing it or restoring matching bytes
  cannot break previous revisions. Editing `original_hash` or ledger rows would desynchronise
  metadata from the chain; no UI action offers it.
- Historical version blobs (`{file_id}/{n-1}`) are not scanned today; a future scan extension
  should treat them as separate findings, not rewrite the current version.
- A backup **database** comparison (dump extraction) is intentionally out of scope; the shipped
  comparison hashes the R2 snapshot's ciphertext only.

### 2026-10-31 - IP blocking is a soft gate (WARN, accepted)

`private.blocked_ips` + the `hooks.server.ts` check block the SvelteKit app origin only. The
browser talks to Supabase (GoTrue/PostgREST/Storage) directly with the anon key, so a blocked IP
can still reach those endpoints outside the app. The gate is for UX/abuse reduction, not a
network boundary. Enforceable alternatives: archive + GoTrue ban for authenticated actors
(already implemented), Vercel Firewall for the app origin, or Supabase network restrictions for
the data plane. The `security.ip_block` permission is seeded but granted to no role; only System
Admins get it via the bypass. The same-day follow-up shipped `/system/security` with
`security.view` + `security.ip_unban` (seeded, granted to no role): `api.unblock_ip` deletes a
block by id and audits `Unblocked IP Address` (notice). The soft-gate caveat is unchanged.

