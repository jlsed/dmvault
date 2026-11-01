# DMVault - Testing Status and Strategy

This document details the test coverage status of DMVault, identifies gaps where critical modules or components lack unit/E2E tests, and outlines the testing strategy for the project.

---

## Testing Stack & Configuration

DMVault is configured to support two levels of testing:

1. **Unit and Component Testing (Vitest)**: Located in `src/` and colocated with the code being tested.
   - Configured in [vite.config.ts](file:///e:/DMVault/vite.config.ts) with two project environments:
     - **`server` project**: Node.js environment. Includes all `src/**/*.{test,spec}.{js,ts}` files except `.svelte` test files. Excludes client-side browser testing.
     - **`client` project**: Headless Chromium browser environment powered by `@vitest/browser-playwright`. Includes `src/**/*.svelte.{test,spec}.{js,ts}` files. Excludes server-only files.
2. **End-to-End Testing (Playwright)**: Located in the `e2e/` folder. Intended to test user journeys and the complete integration of frontend routes, cookies, and Supabase connections.

---

## Existing Test Coverage

Test coverage has grown well past the Foundation Phase — every feature module now has a
colocated Vitest suite (server + browser environments), with 1000+ tests total (**1279 green
across 105 files as of 2026-11-01**). The /reports client picker expanded `server/queries/reports.test.ts`
(parser + sanitized search) and added `api/reports/clients/server.test.ts` (401/503/403/sanitisation/
short-term/no-store/500), `reports/page-state.test.ts` (`selectClient` URL contract), expanded
`reports/page.server.test.ts` (client lock/missing/RPC orchestration), and the browser
`ReportClientPicker.svelte.test.ts` (search/select/clear/error+retry). File-integrity resolution added
`features/security/investigation.test.ts` (11 — chain damage, failed decryption, plaintext
mismatch, ledger mismatch, ciphertext-only warning, consistent evidence, unrun checks, blob
errors, backup verdict flags), expanded `features/security/types.test.ts` (12 — finding/backup
rows plus quarantine/release/dismiss/restore/check payload validation), the scanner merge
planner in `scripts/lib/integrity.test.mjs` (10 — open/increment/quarantine/auto-resolve/path
matching), and a reworked `system/security/page.server.test.ts` (24 — load findings/flags/snapshots
plus quarantine/release/dismiss/check/restore/run-scan actions, permission/503/401/400/404/409/
500 paths, workflow dispatch + revert). The blocked-IP management page added
`features/security/types.test.ts` (6), `server/queries/blocked-ips.test.ts` (3), and
`system/security/page.server.test.ts` (15 — load permission/503/error states + `unblockIp`
action status/cache/permission/transport mapping), and updated the navigation suite to 14
sidebar items. The IP-blocking gate added `utils/ip.test.ts` (4),
`utils/blocked-path.test.ts` (11), `server/services/blocked-ip.test.ts` (9),
`features/audit-logs/types.test.ts` `BlockIpSchema` (5), `hooks.server.test.ts` +5 (blocked
redirect/API 403/exempt paths/address failure/lookup failure), and `audit-logs`
`page.server.test.ts` +14 (load flags + `blockIp` action status mapping, permission/transport/
session guards, markup audit, RPC failure). The in-memory rate limiter added
`server/services/rate-limit.test.ts` (36 — policy mapping/skips, capacity/refill/burst, key
isolation, reset, 10k-key eviction, invalid clock/policy, headers and 429 bodies) and extended
`hooks.server.test.ts` to 16 (429 short-circuit, headers on allow, `_app`/cron bypass, user/IP
keying, unknown IP, limiter fail-open, single `getSession` call). Before that, New-IP login
detection added
`server/services/login-security.test.ts` (7 — first-login baseline, same IP, different IP
with audit + in-app + email fan-out, lookup fail-open, audit-insert fail-open, email
failure fail-open, missing email) and `server/services/login-alert-email.test.ts` (4 —
subject, HTML escaping/both
IPs/button, missing previous IP, plaintext), plus updated route suites (`verify-2fa`,
`verify-email`, `setup`) and the personal security-event filter case. Before that, the
archived-account fix added `hooks.server.test.ts` (7 — unauthenticated redirect, archived
protected/MFA/login routes, active, `unavailable` fail-open, `safeGetSession` eviction),
`server/services/account-status.test.ts` (4), `server/services/auth-ban.test.ts` (4), one
archived-login case in `login/page.server.test.ts`, and ban/unban assertions in
`users/page.server.test.ts` + `users/[id]/page.server.test.ts`. Before that, the login-flow
input hardening: auth schema caps/strict
rules (`features/auth/types.test.ts`, 14 new cases), the pre-auth raw-email injection scan
(`login/page.server.test.ts` +4, `forgot-password/page.server.test.ts` +2), the throttled audit
(new `server/services/injection-guard.test.ts` 4, `audit.test.ts` +3), and MFA validation
tightening (`verify-2fa` +2, `setup-2fa` +2, UUID fixtures), plus `LoginForm.svelte.test.ts` +1
pinning maxlength/autocomplete. Before that, the view-filter write-path fix (restore + profile
edit) and audit Actor names: `users/[id]/page.server.test.ts` `saveUser` write-path cases (4 —
the RPC is used and `from('user_profiles')` is never called, an archived account edits
successfully, a 0-row write returns 404 with no audit entry, an RPC error returns 500 with no
audit entry), `server/supabase/transport.test.ts` (9, transport-retry + error formatting),
`features/audit-logs/export.test.ts` `formatActorName` (3), and two `users/page.server.test.ts`
regressions (status write goes through `api.set_user_status`; a 0-row write returns 404 with no
audit entry); `features/audit-logs/event-types.test.ts` was deleted with the crown badge. Before
that, the Root-account step-up correction (rewritten
`server/services/step-up.test.ts` 8, new `login/verify-2fa/page.server.test.ts` 5,
`login/setup-2fa/page.server.test.ts` 2, and `features/auth/types.test.ts` 3), the
permission-guard sweep (helper
`server/services/permissions.test.ts` 8, new guard suites for `reports` 6, `archive` 7,
`system/health` 3, `system/details` 2, `system/backups` 5, `new-filing` 6, plus 503 cases in
`invoices/new` 8 and `users/add` 6), the audit-log filter suite
(`features/audit-logs/date-range.test.ts` 10, `types.test.ts` 7, `export.test.ts` 12, extended
`server/queries/audit.test.ts` 23, and the route's `page-state.test.ts` 15), plus
`input-injection.test.ts` (9), the forms suite `types.test.ts` (17), and
`application/[id]/page.server.test.ts` (4).
Run via `npm run test:unit` / `npm run test:e2e`.

Representative early coverage (superseded by the fuller suites above):

### 1. Server Unit Tests (Vitest - `server` project)

- [formatter.test.ts](file:///e:/DMVault/src/lib/utils/formatter.test.ts) (4 tests): Verifies formatters like `formatName` handling variations in given and middle names.
- [audit.test.ts](file:///e:/DMVault/src/lib/server/services/audit.test.ts) (6 tests): Mocks the Supabase JS client and verifies correct payload mapping, default severity assignments, custom parameter overrides, and error-handling logging inside `insertAuditLog`; plus `insertThrottledInjectionAudit` — first attempt writes a NULL-actor warning entry, a recent entry for the same IP skips the write (spam throttle), and a throttle-check error fails open to auditing.
- [injection-guard.test.ts](file:///e:/DMVault/src/lib/server/services/injection-guard.test.ts) (4 tests): `auditEmailInjectionAttempt` — clean emails are ignored, raw markup is audited via the service client, non-form (JSON) bodies are skipped without throwing, and audit failures are swallowed so the rejection path never breaks.
- [files.test.ts](file:///e:/DMVault/src/lib/server/queries/files.test.ts) (7 tests): Tests `fetchClientFolders` and `fetchStorageMetrics` query functions, verifying Zod row validation, filtering corrupt rows, database error recovery, and numeric/string metric parsing.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(landing)/login/page.server.test.ts>) (14 tests): Tests the server-side SvelteKit action `actions.login` in `/login/+page.server.ts`. Verifies form validations (including over-long email/password rejection), the raw-email injection scan on invalid input (guard called with the cloned request + normalized IP; never on a valid submission), redirect logic (to MFA setup or MFA verify based on authenticator assurance level), calls to the database service-role RPCs to lock out accounts after consecutive failed attempts, the archived-account block (generic 401 + audit + sign-out, before MFA), and fail-open when the status lookup is unavailable.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(landing)/forgot-password/page.server.test.ts>) (6 tests): The always-success reset-email action (enumeration-safe), the raw-email injection scan on invalid input, and the server-side confirm-endpoint redirect.
- [step-up.test.ts](file:///e:/DMVault/src/lib/server/services/step-up.test.ts) (8 tests): Verifies the second-factor step-up cookie (HMAC-signed, user-bound, 12h TTL): issue/verify round-trip, wrong-user rejection, tampered-signature rejection, expiry, the 10-minute governance freshness window, and clearing.
- [hooks.server.test.ts](file:///e:/DMVault/src/hooks.server.test.ts) (21 tests): Pins the rate limiter — a denied request returns 429 without resolving, allowed responses set `X-RateLimit-*`, `/_app` and `/api/cron/*` bypass the limiter, sessions key by user id and anonymous requests by normalized IP (with an `unknown` fallback), a limiter throw fails open, and `getSession()` is read once — plus the archived-account gate: unauthenticated protected requests redirect; an archived session is signed out before the MFA check on protected and MFA routes; the plain login page renders after the cookies are cleared; an active session resolves; an `unavailable` status fails open without signing out; and `safeGetSession()` evicts an archived session on an otherwise unguarded route. The blocked-IP gate adds: a blocked page request redirects to `/blocked` before the session read, a blocked `/api/*` request returns a JSON 403 with `no-store`, `/blocked` and static assets stay reachable, and an unavailable address/lookup fails open.
- [rate-limit.test.ts](file:///e:/DMVault/src/lib/server/services/rate-limit.test.ts) (36 tests): Covers policy mapping and the skip list, allow/deny at capacity, refill and burst behavior, subject/bucket isolation, `resetRateLimiter()`, the 10,000-key cap with oldest-first eviction, invalid policy/clock fail-safes, header serialization, and the JSON/plain-text 429 bodies.
- [account-status.test.ts](file:///e:/DMVault/src/lib/server/services/account-status.test.ts) (4 tests): `getAccountStatus` maps the caller's own `api.get_my_profile` row to `active`/`archived`, treats a missing row as blocked, and reports `unavailable` + a condensed transport cause instead of an authorization verdict.
- [auth-ban.test.ts](file:///e:/DMVault/src/lib/server/services/auth-ban.test.ts) (4 tests): `setAuthAccountBanned` bans with `'876000h'`, unbans with `'none'`, and logs (without throwing) when the Auth server rejects the update or a transport failure is thrown.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(landing)/login/verify-2fa/page.server.test.ts>) (7 tests): Pins the authenticator-app login path — malformed/non-digit code and non-UUID factorId rejections, challenge-failure rejection, and that a successful TOTP verify issues the governance step-up cookie (regression for the "Fresh verification is required to govern a System Admin account" bug) and redirects.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(landing)/login/setup-2fa/page.server.test.ts>) (4 tests): First-time TOTP enrolment — non-digit codes and non-UUID factorIds are rejected, a rejected code issues no step-up cookie; a verified enrolment issues a fresh one.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(landing)/login/verify-email/page.server.test.ts>) (5 tests): Tests the `sendCode`/`verifyCode` actions for the email alternative: code issuance + email payload + rate-limit, and verification success (step-up cookie + redirect) and failure paths.
- [types.test.ts](file:///e:/DMVault/src/lib/features/auth/types.test.ts) (17 tests): `loginSchema` / `forgotPasswordSchema` / `setupAccountSchema` / `resetPasswordSchema` length caps (email 254, password 128, key material 256/512/128), `.strict()` mass-assignment guards, and markup rejection by format validation; plus `roleDisplayLabel` — the Root marker renders "Root Account" instead of the stored System Admin role, with stored-role and `User` fallbacks.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(admin)/application/[id]/page.server.test.ts>) (4 tests): Tests the `saveApplication` action's input-injection guard — rejects + audits markup in free-text fields and passes clean input through to the team-role check.
- [page.server.test.ts](<file:///e:/DMVault/src/routes/(admin)/system/security/page.server.test.ts>) (24 tests): `/system/security` load permission/503/error states, blocked-IP rows, and integrity findings/flags/snapshots; the `unblockIp`, `quarantineFinding`, `releaseFinding`, `dismissFinding`, `checkBackup`, `restoreFinding`, and `runScanNow` actions — 403/401/400/404/409/429/500 mapping, RPC statuses, IPv4-mapped address normalization, backup-check gating, finding-derived workflow payloads, dispatch-failure revert, and pre-auth cache invalidation on unblock success.
- [blocked-ips.test.ts](file:///e:/DMVault/src/lib/server/queries/blocked-ips.test.ts) (3 tests) + [types.test.ts](file:///e:/DMVault/src/lib/features/security/types.test.ts) (12 tests): `fetchBlockedIpEntries` RPC mapping/failure/empty handling and the `UnblockIpSchema` / `BlockedIpEntrySchema` contracts, plus file-integrity finding/backup-check rows and quarantine/release/dismiss/restore/check payload schemas.
- [investigation.test.ts](file:///e:/DMVault/src/lib/features/security/investigation.test.ts) (11 tests): pure evidence-fusion verdicts — chain damage, failed authenticated decryption, plaintext/ledger mismatch, ciphertext-only changes, unrun checks, blob-hash errors, consistent evidence, and backup-restorable flags.
- [integrity.test.mjs](file:///e:/DMVault/scripts/lib/integrity.test.mjs) (27 tests): status classification, counts, email builders linking to `/system/security`, and the findings merge planner (open/increment/quarantine/auto-resolve/path matching).


### 2. Client Browser Component Tests (Vitest - `client` project)

- [LoginForm.svelte.test.ts](file:///e:/DMVault/src/lib/features/auth/components/LoginForm.svelte.test.ts) (3 tests): Runs inside headless Chromium. Uses `vitest-browser-svelte` to render the login form using Svelte 5 and `sveltekit-superforms`, validating form controls rendering, inline error message displays, and the `maxlength`/`autocomplete` hardening attributes (254/128, `email`/`current-password`).

---

## Untested Modules & Components (Testing Gaps)

The following components and layers have **no unit, integration, or end-to-end test coverage**:

### 1. Rust WebAssembly Cryptography Module (`rust/`)

This is the security core of the application responsible for zero-knowledge client-side encryption.

- **Files**:
  - [lib.rs](file:///e:/DMVault/rust/src/lib.rs) (KEK derivation via Argon2id, pepper integration, SHA-256 hash)
  - [masterkey_generator.rs](file:///e:/DMVault/rust/src/masterkey_generator.rs) (Generates master X25519 key pair, wraps private key with KEK, creates recovery keys)
  - [masterkey_decryptor.rs](file:///e:/DMVault/rust/src/masterkey_decryptor.rs) (Decrypts private key with KEK)
  - [encrypt_file.rs](file:///e:/DMVault/rust/src/encrypt_file.rs) (File encryption via hybrid X25519 ECDH + AES-256-GCM)
  - [decrypt_file.rs](file:///e:/DMVault/rust/src/decrypt_file.rs) (File decryption and SHA-256 hash validation)
  - [block_signature.rs](file:///e:/DMVault/rust/src/block_signature.rs) (Integrity verification blocks)
- **Gap**: There are no unit tests inside the Rust source code (`#[cfg(test)]` or `#[test]`). Nor are there tests checking the compiled WebAssembly binaries directly from SvelteKit.
- **Impact**: High Risk. Cryptographic bugs could lead to silent corruption of user files, failed recovery key creation, or key-leakage vulnerabilities.

### 2. Authentication Hooks & Route Guarding (`src/hooks.server.ts`) — now covered

`hooks.server.test.ts` (21 tests) covers the rate-limiter short-circuit/headers/skips/keying/
fail-open paths, the blocked-IP gate (redirect/API 403/exempt paths/fail-open), the
unauthenticated redirect, the archived-session gate on protected/MFA/login routes, active
resolution, `unavailable` fail-open, and `safeGetSession()` eviction. The AAL
redirect branches (aal1 → setup-2fa, aal2 → verify-2fa) are exercised indirectly via the route
action suites; add dedicated hooks cases if those gates change.

- **File**: [hooks.server.ts](file:///e:/DMVault/src/hooks.server.ts)
- **Residual**: the exact AAL branch selection is not asserted in the hooks suite.

### 3. MFA Setup & Verification Pages (`src/routes/(landing)/login/...`)

These page loaders and action handlers manage MFA factor enrollment and verification.

- **Files**:
  - `/login/setup-2fa`: [page.server.ts](<file:///e:/DMVault/src/routes/(landing)/login/setup-2fa/+page.server.ts>) (load QR, enroll TOTP factor) and [page.svelte](<file:///e:/DMVault/src/routes/(landing)/login/setup-2fa/+page.svelte>) (render UI, display QR, verify setup code)
  - `/login/verify-2fa`: [page.server.ts](<file:///e:/DMVault/src/routes/(landing)/login/verify-2fa/+page.server.ts>) (challenge TOTP verify) and [page.svelte](<file:///e:/DMVault/src/routes/(landing)/login/verify-2fa/+page.svelte>) (render challenge verification form)
- **Gap**: Untested.
- **Impact**: Medium-High Risk. Broken MFA setups could lock administrators out of their accounts, or allow bypassing the TOTP check.

### 4. Supabase Clients & Service Layer (`src/lib/server/supabase/`)

Initializes standard server clients and administrative service-role clients.

- **Files**:
  - [server.ts](file:///e:/DMVault/src/lib/server/supabase/server.ts) (Instantiates client using SvelteKit cookies)
  - [admin.ts](file:///e:/DMVault/src/lib/server/supabase/admin.ts) (Instantiates admin client bypassing RLS, restricted to server contexts)
- **Gap**: Untested.
- **Impact**: Medium Risk. Regression in client creation could break database queries, session updates, or leaks.

### 5. Admin Panel Layout, Sidebar & Shell UI (`src/routes/(admin)/`)

Renders the primary application dashboard, navigation sidebars, and navbar headers.

- **Files/Components**:
  - [AdminNavBar.svelte](file:///e:/DMVault/src/lib/components/admin/AdminNavBar.svelte) (Navbar toggles, logout, user profile dropdown)
  - [AppSidebar.svelte](file:///e:/DMVault/src/lib/components/admin/AppSidebar.svelte) (Collapsible sidebar menus with active routing states)
  - Layouts: `+layout.server.ts` (loads profile/session details) and `+layout.svelte`
  - Dashboard: `/dashboard/+page.svelte` (untested view stub)
  - Endpoints: `/logout/+server.ts` (signs user out via Supabase auth)
- **Gap**: Untested.
- **Impact**: Low-Medium Risk. UI bugs in the sidebar/navbar could break navigation and usability.

### 6. End-to-End Tests (`e2e/`)

- **Gap**: The [e2e/](file:///e:/DMVault/e2e) directory is completely empty. There are no Playwright tests validating actual browser-based user sessions, MFA entry, or file encryption pipelines end-to-end.
- **Impact**: Medium Risk. Without E2E tests, it is difficult to guarantee that the multi-layered SvelteKit-Supabase-WASM auth flow behaves correctly as a unified system.

---

## Testing Strategy & Recommendations

To close the identified gaps, the following testing tasks should be implemented sequentially:

### Phase 1: Rust Crypto Module Verification (Critical)

1. **Rust-Native Unit Testing**: Add standard unit tests in the Rust modules using `#[cfg(test)]`. This enables checking core mathematical functions (Argon2 derivation, AES encryption vectors, X25519 ECDH exchanges) locally via `cargo test` in the `rust/` directory.
2. **Vitest Crypto Integration Tests**: Write a dedicated integration test file in Vitest (e.g., `src/lib/pkg/crypto.test.ts`) that imports the compiled WebAssembly module (`$lib/pkg/rust`) and tests the complete round-trip flow:
   - Deriving KEK from password + salt.
   - Generating keys and wrapping private keys.
   - Encrypting file bytes with the recipient's public key.
   - Decrypting file bytes and confirming that SHA-256 hashes match.

### Phase 2: Security & Routing (High Priority)

1. **Vitest Mocking for `src/hooks.server.ts`**: Create a unit test for hooks (`src/hooks.test.ts`) by mocking SvelteKit's `RequestEvent` and Supabase auth client. Test scenarios:
   - Unauthenticated access to `(admin)` paths must redirect to `/login`.
   - Authenticated access but AAL1 session on `(admin)` paths must redirect to `/login/verify-2fa`.
   - Authenticated session with no enrolled MFA on `(admin)` paths must redirect to `/login/setup-2fa`.
   - Public paths (`/login`, `/reset-password`) must allow requests without auth.
2. **MFA Route Actions Tests**: Write tests for `/login/setup-2fa/+page.server.ts` and `/login/verify-2fa/+page.server.ts` mocking MFA challenges and verification responses.

### Phase 3: Svelte 5 UI Components & Layouts

1. **Browser Component Tests**: Add Vitest browser tests for Svelte 5 components:
   - `AppSidebar.svelte`: Test collapsible behavior, active routes highlighting, and zero-knowledge badge indicator.
   - `AdminNavBar.svelte`: Verify profile dropdown links, logout button calls, and theme toggler changes.
2. **E2E Playwright Tests**: Write core integration flows:
   - **Happy Path Auth**: User logs in with correct credentials -> prompts for TOTP -> enters TOTP code -> arrives at `/dashboard` -> logs out.
   - **MFA Enrollment Path**: New user registers -> forced to enroll in TOTP -> scanned QR -> inputs code -> arrives at `/dashboard`.
   - **Unauthorized Route Traversal**: Direct URL navigation to `/dashboard` redirects to `/login`.
