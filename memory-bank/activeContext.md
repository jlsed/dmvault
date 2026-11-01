# DMVault — Active Context

## Current State

**Feature rebuild is complete.** All admin modules scoped for the 1-month MVP are shipped and
running: authentication (login + email/TOTP 2FA + password reset/recovery), dashboard,
`/application` list + detail, zero-knowledge Application Files + `/files/[id]` Client Vault,
`/client` + `/client/[id]` registry, `/forms` intake wizard, real-time notifications,
`/users` (+ `/users/add` invite, `/users/[id]` 4-tab profile, `/users/[id]/permissions`),
`/invoices` (+ `/invoices/new`, `/invoices/[id]`), `/settings` (Company Details + Backups),
`/reports`, `/archive`, `/system/health`, `/system/security` (blocked IPs + file-integrity
findings), `/account/settings`, `/application/timeline`, and `/audit-logs`. Remaining work is
non-feature: CI/CD, E2E coverage, WCAG, performance tuning, and production monitoring.

Supabase project: `dmvault` (`fudnknuvhfdspnlyqlgs`, ap-northeast-2).

## Recently Completed

### Client report picker on /reports — 2026-11-01

The Client Report no longer requires opening a client profile first. Selecting the Client Report
type now reveals a searchable picker in `/reports` (between the type cards and the period bar).
Typing debounces 300 ms against the new `GET /api/reports/clients?q=…` endpoint, which is gated by
`reports.view` + `clients.view`, sanitizes the term, and returns at most 20 slim active-client rows
(name/TIN/email search). Stale responses are aborted, and failures surface inline with Retry
without blanking a report that already loaded.

`ReportClientPicker.svelte` keeps a local selected value so the chosen client stays visible during
the same-route navigation; the page derives the authoritative selection from
`data.clientReport.client`. Archived/deep-linked clients still render because the selected record
comes from the report payload. A reports.view-only viewer now gets a `ReportLockedCard`
(`clients.view` required) instead of a generic report failure.

`ReportsPageState.selectClient()` writes `report=client&client=<uuid>` while preserving the period
params; the client-detail `Generate Report` deep link keeps working and preselects the picker.

Tests: `server/queries/reports.test.ts` (parser + sanitized search), new
`api/reports/clients/server.test.ts` (401/503/403/sanitisation/short-term/no-store/500), new
`reports/page-state.test.ts`, expanded `reports/page.server.test.ts` (client lock/missing/RPC
orchestration), new `ReportClientPicker.svelte.test.ts` (browser search/select/clear/error+retry).
Suite **1279 green** (105 files); `svelte-check` 0/0; eslint/prettier clean on touched files.

### Share dialogs: multi-recipient picker + Has Access — 2026-11-01

Both sharing dialogs (`ShareFileDialog`, `ShareAllFilesDialog`) now use a single searchable
multi-select picker (`RecipientMultiSelect.svelte`, Popover + Command primitives). Rows show
an initials avatar, the **full** name (so two recipients abbreviated to "J. Ong" stay
distinguishable), a role badge, and an access annotation: **Has Access** (disabled, all files
in scope) or **Access X/Y** (partial, still selectable). Chips summarize the current selection;
Clear/Retry, loading, empty, and keyboard flows are handled in the component.

`ShareRecipientDirectory` (`share-recipients.svelte.ts`) owns the key directory plus a
per-file grant map and refetches them on every open. Its request token drops late responses,
so closing mid-fetch can no longer leave a stale directory for the next open. A failed key
directory RPC is now an explicit error with Retry rather than a fake "no other users have
encryption keys" state; a failed grant lookup simply omits annotations.

`shareFilesWithRecipients` replaces the single-recipient-only bulk path: it shares N files
with N recipients, reports `(done, total)`, counts skipped files once, and keeps the recipient
name on each failure. The insert-conflict message is centralized as
`SHARE_ALREADY_ACCESS_ERROR`; `shareAllFilesWithUser` remains as a wrapper. `formatFullName`
was added to the shared formatter.

Server side, migration `file_share_access` adds `api.list_file_share_access(uuid[])`
(DEFINER impl + INVOKER wrapper, pinned `search_path`, authenticated-only). It returns user
ids only, and only for files where the caller holds `files.share` **and**
`private.can_write_file` - matching the `file_dek_insert` policy. Rolled-back live proof:
a Copyright teammate saw 6 grants on a Copyright file, 0 on a TM file; an Auditor saw 0.
Advisors show no new findings.

### File integrity findings + investigation modal — 2026-11-01

`/system/security` now resolves detected file tampering alongside blocked IPs. The daily
scanner (`scripts/integrity-scan.mjs`) still writes immutable per-run results, and now also
maintains a mutable queue in `private.file_integrity_findings`: one active finding per file
(open/quarantined/restoring), with detection count, latest scan/hashes, first/last detection,
resolution and quarantine actor/note fields. The migration backfilled the queue from the latest
completed scan per file, so existing findings appeared immediately.

**Investigation modal** — each finding opens a dialog that fuses four independent views:
the recorded database baselines (`encrypted_hash` / `original_hash` and the scan result),
a live ciphertext SHA-256 computed in the browser (no decryption), the decrypted plaintext
hash + AES-GCM result from WASM, and the current `file_ledger` block hash plus full chain
verification. `buildInvestigationVerdict` converts these facts into a conservative
recommendation (chain damage and failed authenticated decryption outrank a matching ciphertext
hash). A backup snapshot picker dispatches `restore-file.yml` in `check` mode: the workflow
hashes the snapshot's ciphertext and records the result in
`private.file_integrity_backup_checks`; the modal polls and enables Restore only when the
snapshot matches the recorded baseline. All decryption stays client-side; the server sees
ciphertext and SHA-256 digests only. An optional comparison against the backup **database** was
deliberately left out of scope.

**Resolution actions** — quarantine (`security.file_quarantine`) blocks storage reads,
revisions, ledger appends and new blob uploads; security investigators holding
`security.view` + `files.download` retain read access for evidence. Release returns the finding
to open. Dismiss (`security.file_resolve`) requires a note and lifts quarantine; a later scan
reopens the finding if the issue persists. Restore (`security.file_restore` + `system.backups`)
requires a passing backup check, marks the finding `restoring`, and dispatches
`restore-file.yml` in `restore` mode. That workflow derives the object path and expected hash
server-side, re-checks `file_metadata` before and after upload, verifies the uploaded object's
SHA-256, and only then resolves the finding with a `Restored File From Backup` audit. It never
updates `file_ledger`, `original_hash`, `current_version`, or any historical version blob; a
stale version/path or mid-flight revision aborts and returns the finding to quarantine.

**Chain safety** — the ledger signs `{uploader_id, timestamp_ms, file_hash,
previous_block}`, where `file_hash` is the plaintext hash at that revision. Changing
`encrypted_hash`, quarantining, or restoring the same version's exact ciphertext bytes does not
touch the chain. The system never offers a "change stored hash" action; editing `original_hash`
or ledger rows would desynchronise metadata from history.

**Permissions/data** — `security.file_quarantine`, `security.file_restore`, and
`security.file_resolve` are seeded in the Security category with no role grants (System Admin
bypass; grantable per user/role). Migrations `file_integrity_findings`
(`20261101000001_file_integrity_findings.sql`) and `quarantine_investigator_read`
(`20261101000002_quarantine_investigator_read.sql`) and `file_integrity_findings_indexes` (`20261101000003_file_integrity_findings_indexes.sql`) applied to `dmvault`. The vault rows show a
"Quarantined" badge and suppress preview/download/revision/share; select-all skips quarantined
files. Live rolled-back proof on the real project: list → quarantine → `is_file_quarantined`
true → storage reads 0 for a normal vault user (1 for a security investigator) → release →
quarantine cleared → dismiss → status `dismissed` and the active queue count drops to 0; the
scanner write path through `api.file_integrity_findings` was also exercised. Advisors unchanged
(only the deferred leaked-password warning). New suites: investigation verdict helpers (11),
security type schemas (12), scanner merge planner (8), expanded security route actions (24); total
suite **1226 green** (99 files); `svelte-check` 0/0; eslint/prettier clean on touched files.

**Residual** — the daily scanner still checks only the current version (`storage_path`); older
version blobs are not integrity-scanned. No backup-database hash comparison and no hash
re-baseline/purge action.

### Security page + IP unblock — 2026-10-31

`/system/security` is the blocked-IP management surface. It lists active blocks (IP, reason,
blocker display name, created time, expiry/permanent) and unblocks through a confirmation dialog.
The page load gates `security.view`; the `unblockIp` action gates `security.ip_unban`, resolves and
validates the caller IP for the audit row, calls `api.unblock_ip`, and invalidates the 30 s
pre-auth cache. The RPC deletes the block by id, writes an `Unblocked IP Address` notice with the
old IP/reason/expiry diff atomically, and returns `unblocked | not_found | actor_ip_unavailable`.
The sidebar gains a **Security** item under System. New permissions `security.view` and
`security.ip_unban` are seeded in the Security category (no role grants; System Admin bypass;
grantable per user/role). The existing block path is renamed from "Ban" to "Block" in the UI and
future audit events now use `Blocked IP Address`; historical `Banned IP Address` rows remain
untouched because the trail is append-only. Migration `blocked_ip_management`
(`20261031000002_blocked_ip_management.sql`) applied to `dmvault`. Live rolled-back proof: the
list returns the inserted block, unblock returns `unblocked`, the row is deleted, and the audit
writes `Unblocked IP Address` / notice; the block RPC now writes `Blocked IP Address`. New suites
`features/security/types.test.ts` (6), `server/queries/blocked-ips.test.ts` (3),
`system/security/page.server.test.ts` (15); navigation updated (14 items). Suite **1192 green**
(98 files); `svelte-check` 0/0; eslint/prettier clean on touched files.

### IP blocking (soft gate) — 2026-10-31

`/audit-logs` can now block the IP attached to an audit entry. The "Block IP Address" button opens
a confirmation dialog (optional reason, 24h/7d/30d/permanent; default 7d), then posts to the new
`blockIp` action. The action requires `audit_logs.view` + `security.ip_block`, resolves the
caller's IP for the self-block guard, and calls `api.block_ip`; the RPC resolves the target IP
from `log_id` (never the client), rejects self/NULL/loopback, is idempotent, and writes a
`Blocked IP Address` warning atomically (legacy `Banned IP Address` rows remain untouched). A
pre-auth hook gate redirects blocked page requests to `/blocked` (JSON 403 for `/api/*`) using a
30 s per-instance cache (`blocked-ip.ts`); `/_app`, static assets, `/blocked`, and `/api/cron/*`
are exempt. The permission is seeded but granted to no role — System Admins get it through the
bypass. Migration `ip_blocking` applied to `dmvault` (`20261031000001_ip_blocking.sql`). The
unblock UI/RPC followed in the same-day Security page entry above. Live rolled-back proof: block
+ audit row + view row, self-IP, NULL IP, duplicate, RLS hides rows from the Auditor, expired rows
filtered. New suites `ip` (4), `blocked-path` (11), `blocked-ip` (9), `BlockIpSchema` (5);
`hooks.server.test.ts` +5; `audit-logs` `page.server.test.ts` +14; suite **1166 green** (95
files); `svelte-check` 0/0; eslint/prettier clean on touched files.

### In-memory rate limiter (2026-10-23)

`$lib/server/services/rate-limit.ts` adds a per-instance token bucket wired into
`hooks.server.ts` after the local JWT read and before the account-status/MFA gates. Buckets:
`auth` 60/10 min, `api` 120/min, `mutation` 60/min, `page` 600/min (first match wins); skips
`/_app`, `/favicon.ico`, `/robots.txt`, static extensions (not `.json` — SvelteKit data
requests use `__data.json`), `/api/cron/*`, OPTIONS and HEAD. Authenticated requests are keyed
by `user:<uuid>` and anonymous ones by `ip:<address>` (`::1` → `127.0.0.1`, `unknown` on
adapter failure). Every limited response carries `X-RateLimit-Limit` / `-Remaining` / `-Reset`
through `event.setHeaders`; a 429 adds `Retry-After` + `Cache-Control: no-store` and is JSON
for `/api/*` or JSON `Accept`, plain text otherwise. The store is capped at 10,000 keys
(lazy sweep every 256 consumes, then oldest-first eviction) and every unexpected error fails
open with logging throttled to once per minute. The hook still calls `getSession()` exactly
once and reuses it for both keying and the route guard. **Known limitation:** the Map is
per serverless instance (cold-start reset, no cross-instance coordination) — it is a flood
gate, and the DB login lockout remains the authoritative credential-stuffing defense. No
migration, no dependency. Tests: new `rate-limit.test.ts` (36: policy mapping/skips, capacity,
refill, burst, isolation, reset, 10k eviction, invalid clock/policy, headers, 429 bodies) and
`hooks.server.test.ts` +9 (429 short-circuit, headers on allow, `_app`/cron bypass, user/IP
keying, unknown IP, fail-open, single `getSession`); suite **1104 green** (90 files);
`svelte-check` 0/0; eslint + prettier clean on touched files.

### New-IP login detection + alerts (2026-10-22)

Successful sign-ins now compare the current IP against the account's most recent
`Logged In` audit row. A different IP appends a `Login From New IP` warning and sends
both an in-app notification and a Resend email to the account owner; the first-ever
login establishes the baseline silently. No schema change — the append-only audit
trail (`api.audit_logs`, RLS `audit_logs_select_own`) is the login-IP history.

- **Service** — `$lib/server/services/login-security.ts` (`recordSuccessfulLogin`)
  reads the latest prior login IP, writes the standard `Logged In` entry, then writes
  the new-IP warning (with an `IP Address` old/new diff) and fans out alerts. Every
  read/write/delivery failure fails open: the login never breaks because an alert could
  not be sent.
- **Login paths** — `/login/verify-2fa` (TOTP), `/login/verify-email` (email code) and
  `/setup` (first-time setup) all route their `Logged In` write through the service;
  existing detail text (`2FA Verified`, `Email Code Verified`, `first-time account
  setup`) is preserved.
- **Alerts** — in-app notification (`insertNotificationBatch`, self recipient, link
  `/account/settings`) plus `sendNewIpLoginEmail` (`$lib/server/services/email.ts`),
  whose HTML/text builders live in the pure `login-alert-email.ts` module. Recipient is
  the account owner; IPs are HTML-escaped.
- **UI** — the new event is in `SECURITY_EVENT_TYPES` (personal Security filter) with an
  `IconMapPin` icon. `/audit-logs` needs no change: categories come from the trail and
  severity/IP/GeoIP rendering already exists. Because the audit row is `warning`, it also
  flows into the reports integrity `security_alerts` list automatically.
- **No migration** — `idx_audit_logs_actor` backs the per-actor lookup.
- **Tests** — new `login-security.test.ts` (7: baseline, same IP, different IP + both
  alerts, lookup fail-open, audit-insert fail-open, email failure fail-open, missing email) and
  `login-alert-email.test.ts` (4: subject, escaping/both IPs/button, missing previous IP,
  plaintext); route suites updated for the new service. Suite **1059 green** (89 files);
  `svelte-check` 0/0; eslint + prettier clean on touched files.

### Archived-account login + data-access block (2026-10-22)

The 2026-09-18 "Still to migrate" note called out that no archived-account login block
existed in `hooks.server.ts`. A full audit found the gap was wider: `safeGetSession()`/login
never read `is_active`, and `private.has_permission()` (the RLS gate) ignored it too — so an
archived user with a still-valid access token could read/write through PostgREST/Storage
directly, and nothing banned the GoTrue account, so refresh tokens kept working.

- **App-layer block** — `$lib/server/services/account-status.ts` (`getAccountStatus`,
  `active | archived | unavailable`) reads `api.get_my_profile` (`maybeSingle`; 0 rows =
  archived; transport/DB error = `unavailable`). `hooks.server.ts` caches it per request as
  `locals.getAccount()`, checks it before the MFA/redirect decisions on
  `protectedRoutes | mfaRoutes | authRoutes`, and also inside `safeGetSession()` for
  API/landing callers. A definitive `archived` verdict calls `signOut()` (global: revokes
  refresh tokens + clears cookies) and redirects to `/login`; the plain login page is allowed
  to render so there is no `/login` ↔ `/dashboard` loop. `unavailable` fails open and logs,
  as chosen (the GoTrue ban + RLS gate are the backstops). `(admin)/+layout.server.ts`
  reuses the cached profile instead of a second `get_my_profile` RPC.
- **Login** — `/login` verifies the account status after `signInWithPassword` succeeds; an
  archived account is audited (`Archived Account Login Blocked`, warning, actor = the
  archived user), signed out, and returned the generic `Invalid email or password` 401 before
  MFA. Same enumeration-safe response as a bad password.
- **GoTrue ban** — `$lib/server/services/auth-ban.ts` (`setAuthAccountBanned`) mirrors
  `is_active` into `auth.admin.updateUserById({ ban_duration: '876000h' | 'none' })` on every
  status write: `/users` `setUserStatus`, `/users/[id]` `setUserStatus`, and `/users/[id]`
  `saveUser`. Best-effort; the DB remains authoritative and a failed sync is logged.
- **Data-layer gate** — migration `20261022000001_archived_account_access_gate.sql` (applied
  as `archived_account_access_gate`): `private.has_permission` returns false for
  inactive/missing profiles *before* the System Admin bypass;
  `private.get_my_permissions_impl` returns `{}`; `private.current_user_role` returns NULL;
  `application_files_delete` also requires an active profile. Live rolled-back proof: active
  System Admin → `has_permission(..., 'users.view')` **true**, archived in-transaction →
  **false**. Follow-up `20261022000002_archived_file_dek_gate.sql` (applied as
  `archived_file_dek_gate`) adds the same active check to `private.is_file_uploader` and
  `private.has_file_dek`, closing the one policy path without a `has_permission` conjunct: an
  archived uploader could otherwise insert a wrapped DEK for an accomplice before the access
  token expired. Live proof: active uploader/recipient **true**, archived in-transaction
  **false/false**. `20261022000003_archived_audit_insert_gate.sql` (applied as
  `archived_audit_insert_gate`) makes `audit_logs_insert` require an active profile too, so an
  unexpired token cannot forge audit entries. Advisors unchanged (only the deferred
  leaked-password warning).
- **Tests** — new `hooks.server.test.ts` (7: unauthenticated redirect, archived
  protected/MFA/login, active, `unavailable` fail-open, `safeGetSession` eviction),
  `account-status.test.ts` (4), `auth-ban.test.ts` (4), login test +2 (archived block +
  fail-open), `/users` status assertions, `saveUser` ban/unban +2. Suite **1048 green** (87 files); `svelte-check` 0/0;
  eslint clean on all touched files; `prettier --check` clean on touched files (repo-wide
  `npm run lint` still flags pre-existing unformatted files not touched here:
  `scripts/demo-files-manifest.json`, `skills-lock.json`, `DeleteUserDialog.svelte`,
  `InviteAgainDialog.svelte`, `application/[id]/page.server.test.ts`, `users/[id]/+page.svelte`,
  `users/+page.svelte`, `users/add/+page.server.ts`, `(landing)/+layout.svelte`,
  `auth/callback/+page.svelte`).

### Login flow input hardening — caps, injection guard, MFA validation (2026-10-18)

The auth flow was the last module without the app-wide input-guard + length-validation
treatment. An audit of the login page found two pre-auth unbounded-input vectors and a missing
detection trail:

- **`z.email()` has no length limit.** Verified live: a 5,000-character email passed
  `loginSchema` and was forwarded to GoTrue and to `api.pre_check_login_lockout` (which does no
  truncation — only `process_failed_login` caps at 254). The password field had **no maximum at
  all** (`min(7)` only), so a multi-MB password reached GoTrue hashing. Auth schemas now share
  `EMAIL_MAX_LENGTH = 254` / `PASSWORD_MIN_LENGTH = 7` / `PASSWORD_MAX_LENGTH = 128`
  constants (`features/auth/types.ts`) so login, setup and reset can never disagree on the
  password contract (change-password already capped at 128 — an uncapped setup password would
  have become unloggable); setup/reset key-material fields are capped mirroring
  `ChangePasswordSchema` (encrypted 256 / salt 512 / nonce 128 / public 256) and
  login/forgot/setup/reset schemas are `.strict()`.
- **Pre-auth injection guard, throttled.** Any string passing `z.email()` can never contain
  markup (verified against the live regex), so the guard's value is the audit trail. The
  `/login` and `/forgot-password` actions clone the request before `superValidate` consumes it
  and scan the **raw** email via `$lib/server/services/injection-guard.ts`
  (`auditEmailInjectionAttempt`). The audit entry (`Input Injection Attempt`, warning, actor
  **NULL** via service client) is written by `insertThrottledInjectionAudit`
  (`$lib/server/services/audit.ts`): **one per IP per 15-minute window** — spam beyond the
  first attempt is still rejected but not re-audited. Responses stay the generic invalid-form
  `400` (enumeration-safe). The password field is deliberately **not** markup-scanned
  (legitimate passwords may contain tag-shaped text; GoTrue hashes it and it is never
  rendered) — only length-capped.
- **MFA actions tightened.** `/login/verify-2fa` and `/login/setup-2fa` now require
  `code` to be exactly 6 digits (`/^\d{6}$/`, was `length !== 6`) and `factorId` to be a UUID
  (`z.uuid()`), matching `/account/settings` `verifyMfa`; previously any 6-char string and any
  factorId string were forwarded to GoTrue.
- **UI mirrors.** `LoginForm` gains `maxlength` (254/128) + `autocomplete="email"` /
  `"current-password"`; `ForgotPasswordForm` caps email at 254; `SetupAccountForm` /
  `ResetPasswordForm` cap both password fields at 128 and their client-side checks mirror the
  schema (`length > 128` → inline error).
- **Tests.** `features/auth/types.test.ts` now covers the schema caps/strict rules (16 new
  cases); `login/page.server.test.ts` adds raw-markup scan + over-long email/password rejection
  and a "no scan on valid submission" case; `forgot-password/page.server.test.ts` adds the
  guard cases (context now supplies `getClientAddress`); `audit.test.ts` covers the throttle
  (first write / skip within window / fail-open on check error); new
  `server/services/injection-guard.test.ts` (4); `verify-2fa`/`setup-2fa` suites use UUID
  fixtures + non-digit/non-UUID rejection cases; `LoginForm.svelte.test.ts` pins the maxlength
  and autocomplete attributes. Suite **1024 green** (83 files); `svelte-check` 0/0; eslint +
  prettier clean on all touched files.
- **Known residual (out of scope):** per-IP app-layer rate limiting on login beyond the
  existing DB lockout + throttled audit; `AddUserFormSchema.email` in the admin invite flow
  still lacks a max length (same gap, different module).

### Archived-account restore + profile edit + audit Actor names + Root badge removed (2026-09-18)

The second live Root session surfaced three defects, two of them sharing one root cause.

- **Restoring an archived account reported success but changed nothing.** `/users` and
  `/users/[id]` wrote `is_active` through `api.user_profiles` — a security-invoker view whose
  definition ends `WHERE is_active = true`. An automatically-updatable view only matches rows
  **visible through it**, so the view's `WHERE` clause filters an `UPDATE` exactly as it filters a
  `SELECT`. Archiving worked (the target was still active, hence visible, at write time); restoring
  targeted a row the view does not expose, so the `UPDATE` matched **zero rows**. PostgREST reports
  an empty result as success, not an error, so the action wrote a `Restored Account` audit entry and
  returned `{ success: true }` while the account stayed archived. Fixed by migration
  `20260918000002_user_status_rpc_and_audit_actor_names.sql`: `api.set_user_status(p_user_id,
  p_is_active)` (two-tier `private.set_user_status_impl` SECURITY DEFINER with an explicit
  `users.archive` guard + `SET search_path = ''`, plus the `api` INVOKER wrapper) writes
  `private.user_profiles` directly and returns the affected-row count. Both actions now call it and
  treat `0` as `fail(404)` — a no-op can never be logged as success again. The
  `guard_user_governance` BEFORE UPDATE trigger is untouched and remains the System-Admin-immunity /
  Root-immutability enforcement layer; the RPC bypasses only the *view* filter. Live proof (inside a
  rolled-back transaction, as Root's JWT): old view `UPDATE` = **0 rows**, new RPC = **1 row**,
  `is_active` `false → true`.
- **The audit Actor column showed "Unknown"/"System" for real people.** `AuditLogTable` /
  `AuditLogDetailsSheet` rendered the actor from the PostgREST `user_profiles(...)` embed, which
  resolves through that same `is_active = true` view — so archived actors lost their profile row and
  fell through to "System" (they are humans, not automation), and the Root row (NULL names) rendered
  "Unknown". `private.list_audit_actors_impl` (which reads `private.user_profiles` directly) now
  returns a real display name — full name, else the auth **email** — and the page threads that
  vocabulary into the table, the details sheet and the CSV export. Only `actor_id IS NULL` renders
  "System" now. Live: archived actors resolve to their names, Root resolves to
  `sedillojohnlawrence@gmail.com`.
- **The violet "crown" badge on Root event types is removed** (user decision, superseding RC-7's
  accent). Because it keyed off *event type*, only 5 event types carried it — so a Root **archive**
  looked special while a Root **restore**, an edit of a normal user, or a Root export did not. Root's
  trace is now the distinct `Root … Account` event-type text alone.
- **`/audit-logs` option fetches are transport-hardened.** `fetchAuditLogActors` /
  `fetchAuditLogEventTypes` (and the paginated log query) now run through a new
  `$lib/server/supabase/transport.ts` (`isTransportError` / `formatSupabaseError` /
  `withTransportRetry`, 3 attempts, 2 s/4 s backoff, transport errors only — the server-side twin of
  the Root-bootstrap helpers), so the `Failed to fetch audit log actors: TypeError: fetch failed`
  blip no longer empties the pickers, and logs print the condensed cause line instead of the raw
  undici dump.
- **The profile-edit action was the last write left on that filtered view — now fixed.**
  `saveUser` on `/users/[id]` wrote every editable field (names, role, contact, address, status)
  through `api.user_profiles`, so **editing an archived account matched zero rows** and PostgREST
  again reported that as success: the action audited `Edited Account` and returned
  `{ success: true }` while nothing changed. (The profile still *loaded* — `get_user_profile_detail`
  reads `private.user_profiles` directly — so the action reached the write and silently no-op'd.)
  Migration `20260918000003_update_user_profile_rpc.sql` adds `api.update_user_profile(...)`
  (two-tier `private.update_user_profile_impl` SECURITY DEFINER with an explicit `users.edit`
  guard + `SET search_path = ''`, plus the `api` INVOKER wrapper) writing `private.user_profiles`
  directly and returning the affected-row count; `saveUser` calls it and maps `0 → fail(404)`
  (500 on RPC error). `guard_user_governance` remains the enforcement layer — a non-Root System
  Admin still gets the immunity error through the RPC, and a non-admin actor gets
  `Access denied: missing users.edit permission` rather than reaching RLS. Live proof (rolled-back
  transaction, as Root's JWT, target = the archived System Admin `Gabrielle Vivian Francisco`):
  old view `UPDATE` = **0 rows**, new RPC = **1 row**, address landed on the base table, row still
  archived.

Tests: new `server/supabase/transport.test.ts` (9), `formatActorName` (3), two `setUserStatus`
regression cases (restore-via-RPC; "0 rows → 404 with no audit entry"), four `saveUser` write-path
cases (RPC-not-view routing + `from` never called; archived-account edit; "0 rows → 404 with no
audit entry"; RPC error → 500 with no audit entry), `event-types.test.ts` deleted with its module.
Suite **995 green** (83 files); `svelte-check` 0/0; `eslint` clean (one pre-existing
unused-binding error in `/login/+page.server.ts` fixed in passing). Migrations applied as
`user_status_rpc_and_audit_actor_names` + `update_user_profile_rpc`; advisor unchanged (only the
deferred leaked-password warning). `/users/[id]` now has no view-based writes left — status goes
through `api.set_user_status` and the profile edit through `api.update_user_profile`. **Still to
migrate:** `changeRole` on `/users` (`+page.server.ts`) still writes `role` through the view, so
changing the role of an *archived* account silently no-ops and is audited as success — the row
action is offered regardless of `is_active`. (The self-service `saveProfile` no-op is now
unreachable: archived sessions are evicted by `hooks.server.ts` — see the 2026-10-22 entry.)

### Root governance unblocked — step-up marker + "Root Account" label (2026-09-18)

First live Root session surfaced two defects:

- **Archiving a System Admin always failed** with `Fresh verification is required to govern a
  System Admin account. Please sign in again to confirm your identity.` Normal accounts archived
  fine. Root cause (confirmed from the audit trail — the Root login at `10:59:40` was
  `Logged In (2FA Verified)`, i.e. the authenticator-app path): the RC-3/RC-5 step-up marker was
  issued **only** by `/login/verify-email`. `/login/verify-2fa` reaches AAL2 natively and wrote
  no marker, so `hasFreshGovernanceStepUp()` was permanently `false` for every TOTP user and the
  error's advice ("sign in again") could never help. The marker is now factor-neutral —
  `STEP_UP_COOKIE_NAME = 'dmvault_step_up'`, `issueStepUpCookie` / `verifyStepUpCookie` /
  `verifyFreshStepUpCookie` / `clearStepUpCookie` (was `EMAIL_MFA_COOKIE_NAME` /
  `issueEmailMfaCookie` / …) — and is issued by **every** second-factor success:
  `/login/verify-2fa`, `/login/setup-2fa` and `/login/verify-email`. `hooks.server.ts`, the
  `/logout` clear and `governance.ts` were renamed to match; the 10-minute governance freshness
  window is unchanged, so a lingering Root session still cannot govern an admin.
- **The navbar mislabelled Root as "System Admin"** (Root is a `private.root_accounts` marker on
  an ordinary System Admin login, D3 — not a role). `(admin)/+layout.server.ts` now loads
  `isRoot` (the fail-closed `api.is_root()` oracle) and passes it to `AdminNavBar`, and the
  shared pure helper `roleDisplayLabel(role, isRoot)` (`$lib/features/auth/types.ts`) renders
  "Root Account". The same helper fixes the `/account/settings` profile badge (its load already
  has the layout data via `parent()`), so the two surfaces cannot drift.

New/updated tests: `verify-2fa/page.server.test.ts` (5 — pins the step-up issuance regression),
`setup-2fa/page.server.test.ts` (2), `features/auth/types.test.ts` (3), rewritten
`step-up.test.ts` (8). Suite **980 green** (83 files); `svelte-check` 0 errors/0 warnings;
`eslint` clean. Note: the renamed cookie means existing sessions must re-verify once — the old
`dmvault_email_mfa` cookie is simply ignored (inert) until it expires.

### Root bootstrap hardening — first live run (2026-09-18)

The one-time Root runbook (`scripts/bootstrap-root.mjs`) failed on its first real invocation with
`Failed to check the Root account state: TypeError: fetch failed`. The database was healthy
(`dmvault` ACTIVE_HEALTHY, `private.root_accounts` empty, `api.is_root_bootstrapped()` returning
`false`): supabase-js was reporting a transient undici transport failure — a
`ConnectTimeoutError … (UND_ERR_CONNECT_TIMEOUT)` / `ENOTFOUND` — and dropping the real reason
into `error.details`, which the runbook never printed. Two independent faults were fixed:

- **Transport resilience + honest errors.** `scripts/lib/root-bootstrap.mjs` gained
  `isTransportError`, `formatSupabaseError` (condenses the multi-line undici dump to its cause
  line), `buildServiceFailureMessage`, and `withTransportRetry` (3 attempts, 2 s/4 s backoff,
  injectable sleep). Only transport failures retry, so a PostgREST verdict (PGRST202, 403) is
  returned untouched; every service-role call in the runbook — guard read, invite, promote, marker
  RPC, audit, action-link regeneration — now goes through it. The post-marker regeneration step
  warns instead of throwing, so a completed bootstrap is never discarded.
- **Handover link that actually works.** GoTrue silently rewrote the invite `redirect_to` from
  `https://dmvconsulting.app/auth/callback` to the Site URL root because the apex origin is **not**
  in the project's Redirect URLs allow-list; only `/auth/callback` consumes the invite tokens, so
  the owner would have landed on the landing page with unread `#access_token` params.
  `https://www.dmvconsulting.app/auth/callback` **is** allow-listed (verified via
  `generateLink`), `APP_URL` was added to `.env` as `https://www.dmvconsulting.app`, and
  `buildRedirectRewriteWarning` + `actionLinkRedirectTo` now surface any future rewrite instead of
  letting it pass silently (`appUrlNotice` covers the unset case).
- **Live result:** Root bootstrapped for `sedillojohnlawrence@gmail.com` — marker in
  `private.root_accounts`, profile `System Admin` / active, `Root Bootstrap` audit at NULL actor;
  a second run refused and audited `Root Bootstrap Attempt Blocked` (exit 1). Helper tests 31
  green; `prettier --check` clean.

### Advisor lint 0011: pinned `search_path` on the last 3 `api.*` functions (2026-09-18)

Security Advisor flagged `api.get_audit_log_stats`, `api.get_dashboard_application_stats`, and
`api.get_dashboard_revenue_stats` as `function_search_path_mutable`. Two distinct faults: the
dashboard wrappers were created by `20260801000002` with no `SET` clause (only their
`private.*_impl` halves were pinned), and `api.get_audit_log_stats` was never in a migration at
all — it was created directly against the database when `/audit-logs` shipped and still carried
PUBLIC EXECUTE, so a from-scratch rebuild would have lost the RPC the stat cards call.

- Migration `20260918000001_pin_api_function_search_path.sql` re-creates all three with
  `SET search_path = ''` (bodies are fully qualified, so behaviour is unchanged) plus
  `REVOKE ALL FROM PUBLIC, anon` / `GRANT EXECUTE TO authenticated`, and reproduces the
  `get_audit_log_stats` body verbatim from the live catalog to close the drift.
- `api.get_audit_log_stats` stays SECURITY INVOKER on purpose: it reads the `api.audit_logs`
  security-invoker view, so `private.audit_logs` RLS (`audit_logs.view` OR
  `audit_logs_select_own`) remains the enforcement layer — no explicit `has_permission()` guard
  needed, unlike the SECURITY DEFINER audit-log filter impls in `20260917000004`.
- Verified: `proconfig = {search_path=}` on all three, ACL = `postgres` + `authenticated` only, a
  DB-wide `pg_proc` sweep found no other unpinned function in `api`/`private`, advisor 0011 is
  clear (only the knowingly-deferred leaked-password warning remains), and a live
  `api.get_audit_log_stats()` call returns JSON.
- Rule refinement: pin `search_path` on **both** halves of the two-tier pattern — the advisor
  reads `pg_proc.proconfig`, so a fully qualified INVOKER wrapper still lints without its own
  `SET search_path`.

### Permission-guard hardening: 503 ≠ 403, all route guards (2026-09-17)

A transient Supabase transport failure (undici `ConnectTimeoutError`, 10s connect timeout to
`<ref>.supabase.co:443`) on `/audit-logs` surfaced as **403 "Unauthorized access to audit logs"** —
an authorization verdict for what was actually an unreachable server. Root cause: the guard logged
`permError` and then fell through to `hasPermission(userPermissions ?? [], …)`, so `null` data was
read as "no permissions granted".

- **Shared helper** — `$lib/server/services/permissions.ts` now owns the invariant:
  `verifyPermissions(supabase)` → `{ status: 'verified', permissions }` |
  `{ status: 'unavailable', error }` (logging `'Failed to load user permissions:'`), plus
  `verifyPermission(supabase, key)` → `'granted' | 'denied' | 'unavailable'` and
  `PERMISSIONS_UNAVAILABLE_MESSAGE`. A *successful* check that granted nothing still resolves as
  `verified` → `[]`, so the fail-closed **403** is unchanged; only a **failed** check becomes
  **503**. RLS/RPC policies remain the enforcement layer — the guard decides which error the caller
  sees. Loads use `error(503, …)`, actions `fail(503, …)` with their existing payload key.
- **Applied everywhere the conflation existed** — the earlier "9 remaining guards" note
  under-counted: the identical destructure-only-`data` bug sat in **20 route files / 30 guard
  sites**. All converted: `audit-logs` load + CSV export, `application`, `application/timeline`,
  `application/[id]` (4), `archive` (load + restore + purge), `client`, `client/[id]`,
  `files` (2), `files/[id]` (3), `invoices/[id]` (3), `invoices/new` (load + 2),
  `new-filing` (load + submit), `reports` (load + export), `system/health`, `system/details`,
  `system/backups` (3), `users` (5), `users/add` (load + invite), `users/[id]`, `users/[id]/+layout`,
  `users/[id]/permissions` (load + 4). The four boolean local gates (`callerHasPermission` ×2,
  `requireInvoiceEditor`, `canManageBackups`, `requireManageAccess`) were deleted in favour of the
  verdict idiom. `api/search` already inspects the error (fails closed to `{ results: [] }`) and was
  left alone.
- The `(admin)` layout guard was already correct — it is deliberately **fail-open**
  (`if (!permError && !canAccessRoute(...))`) for exactly this reason, so it does not share the bug.
- Tests: **+45** — helper `permissions.test.ts` (8), new guard suites for `reports` (6),
  `archive` (7), `system/health` (3), `system/details` (2), `system/backups` (5), `new-filing` (6),
  and 503 cases added to `invoices/new` (4) and `users/add` (4), all built on the real supabase-js
  error shape (`{ message: 'TypeError: fetch failed', details, hint: '', code: '' }`).
  Suite **949 green**; `svelte-check` 0 errors.

### Audit-log rich filter surface (2026-09-17)

`/audit-logs` filtering went from three controls (search, single severity, sort) to the full trail
surface:

- **New dimensions** — multi-select **severity**, multi-select **event category**, multi-select
  **actor** (incl. a "System" option for `actor_id IS NULL`), and a **local-day date range** with
  `Today / Last 7 days / Last 30 days / All time` presets. OR within a dimension, AND across
  dimensions. IP and location stay excluded by design.
- **URL contract** — comma-separated single keys (`severity=danger,warning`,
  `event_type=A,B`, `actor=<uuid>,system`) plus `from`/`to` as **half-open ISO instants**
  (`timestamp >= from AND timestamp < to`). `parseAuditLogQuery` validates severities against the
  enum, actors against UUID-or-`system`, caps multi-value lists, and normalizes/ignores
  unparseable date bounds.
- **Timezone semantics** — `timestamp` is `timestamptz` and rows render in the viewer's local
  timezone, so the client converts the picked local day(s) to instants
  (`src/lib/features/audit-logs/date-range.ts`, pure + unit-tested) rather than filtering on UTC
  midnights.
- **Filter vocabularies from the trail itself** — `supabase/migrations/20260917000004_audit_log_filter_options.sql`
  (applied to `dmvault` as `audit_log_filter_options`) adds `api.list_audit_event_types()`
  (categories + frequency counts, e.g. `DECRYPT_FILE` 108, `Logged In` 95) and
  `api.list_audit_actors()` (trail actors only). Two-tier `private.*_impl` (SECURITY DEFINER,
  `search_path = ''`) + `api.*` (SECURITY INVOKER) wrappers, both internally gated on
  `has_permission(auth.uid(), 'audit_logs.view')`. Deliberately **not** `api.list_users`, which is
  `users.view`-gated (an audit-only role cannot call it) and would leak the entire staff directory.
  Security advisor clean (no new lints).
- **UI** — `AuditLogFilters` rebuilt as a rich panel over a new `AuditLogMultiSelect` (checkable
  list, no new dependency); new `AuditLogDateRange` (two single `Calendar`s + presets, since the
  project ships no range-calendar primitive); the date control sits inline in the toolbar, the rest
  in the popover. `AuditLogTable` gained an **Actor** column so the filtered dimension is visible.
  The chips row was extracted to `AuditLogFilterChips` (keeps the page within its size budget) and
  now covers every dimension.
- **Bugs fixed in the previous filter code** — `clearFilters()` cleared `sort_by`/`sort_order` while
  the URL uses `sort`, so "Reset all" left the sort applied; the chips row and the Filters badge
  counted only severity (an `event_type`-only URL showed no chips and the wrong empty-state copy);
  the toolbar's "Clear all" cleared severity only; `isDefaultView()` missed `sortBy`, `actor`, and
  the date keys, so some filtered views silently auto-reloaded instead of showing the "N new
  events" pill.
- **Tests** — new `date-range.test.ts` (10) and `types.test.ts` (7); extended `audit.test.ts`
  (23, incl. multi-value/actor/date predicates + the two option RPCs), `export.test.ts` (12),
  `page-state.test.ts` (15), `page.server.test.ts` (3). Suite 904 green; `svelte-check` clean;
  eslint clean.

### Audit trail CSV export (2026-09-17)

`/audit-logs` can now be exported as CSV for legal reporting and external security audits. The
export covers the **whole currently-filtered set** (search + severity + event type + sort), not
just the visible page:

- **Endpoint** — `/(admin)/audit-logs/export/+server.ts` (GET). Gates on `audit_logs.view`
  (401 without a session, 403 without the permission — RLS alone is insufficient because the
  `audit_logs_select_own` policy would silently return only the caller's own rows), reuses
  `parseAuditLogQuery`, and returns `text/csv` with `Content-Disposition`, `cache-control:
  no-store`, and an `x-audit-truncated` flag. The export is itself audited (`notice`,
  `Exported Audit Trail`, recording row count + filter summary + IP).
- **Query** — `$lib/server/queries/audit.ts` refactor: `fetchAuditLogs` and the new
  `fetchAuditLogsForExport` now share `runAuditLogPage` (identical filter/sort semantics).
  The export pages internally in 1,000-row chunks (PostgREST cap) up to
  `AUDIT_LOG_EXPORT_MAX_ROWS = 10_000`, trims over-returns defensively, and reports
  `truncated` when more rows matched than were collected.
- **Serialization** — `$lib/features/audit-logs/export.ts` (pure): reports-style preamble
  (title, generated timestamp, filters, row count) → header → data rows, RFC 4180 via the
  existing `CsvReportBuilder`/`escapeCell`; `changes` flattened as `field: "old" → "new"`
  joined by ` ; `; a trailing note when truncated; `auditTrailFilename()` →
  `dmvault-audit-trail-<YYYY-MM-DD>-<HHmmss>.csv`.
- **GeoIP** — `resolveIpLocationsBounded()` added to `$lib/server/services/geoip.ts`: unique
  IPs only, fixed worker pool (10), capped at 200, per-lookup hard timeout. Prevents a 10k-row
  export from fanning out thousands of simultaneous ipwho.is requests.
- **UI** — new `AuditLogExportButton.svelte` (single "Export CSV", spinner + `svelte-sonner`
  toasts, truncation warning) rendered inside `AuditLogToolbar`; fetches → blob → download.
- **Tests** — `export.test.ts` (11), `fetchAuditLogsForExport` block in `audit.test.ts` (+4),
  `export/server.test.ts` (4). Note: route test files must NOT use a `+` filename prefix
  (`+server.test.ts` breaks `svelte-kit sync`) — name it `server.test.ts`, matching the
  existing drop-the-plus convention.

### Users/[id] input-injection guard + validation hardening (2026-09-07)

The user profile edit action (`saveUser`) in `/users/[id]` now matches the input-guard + length
validation hardening applied to every other free-text module:

- `+page.server.ts` (`saveUser`): added a `firstMarkupField` scan over `first_name`,
  `middle_name`, `last_name`, `contact_number`, and `address` before any DB write. On detection it
  writes an `Input Injection Attempt` audit entry (warning, actor + field + kind + snippet + IP) and
  returns `fail(400)`. The actor + IP are resolved once up front and reused for both the guard audit
  and the `Edited Account` audit.
- `types.ts` (`UpdateUserSchema`): now `.strict()` (mass-assignment guard, matching
  `UpdateClientSchema` / `UpdateApplicationSchema` / `UpdateProfileSchema`). Length/format caps
  (names 100, role 50, contact 30 + phone regex, address 500) were already present.
- `UserDetailSections.svelte`: `maxlength` aligned with the schema on `first_name` / `middle_name` /
  `last_name` (100) and `address` (500); contact number is already capped by `PhoneInput`.
- Tests: new `page.server.test.ts` (3) covering saveUser markup rejection + clean pass-through;
  new `UpdateUserSchema` block in `types.test.ts` (5) covering strict/length/format/trim.
- `/users/[id]/permissions`: `createRole` (`name` / `description`) and the `note` fields of
  `saveOverrides` / `saveRolePreset` run the same `firstMarkupField` guard before any DB write;
  covered by a new `permissions/page.server.test.ts` (3).

### Account/settings input-injection guard + validation hardening (2026-09-07)

The personal account settings page (`/account/settings`) now matches the input-guard + length
validation hardening applied to every other free-text module:

- `+page.server.ts` (`updateProfile`): added a `firstMarkupField` scan over `first_name`,
  `middle_name`, `last_name`, and `contact_number` before any DB write. On detection it writes an
  `Input Injection Attempt` audit entry (warning, actor + field + kind + snippet + IP) and returns
  `fail(400)`. `verifyMfa` now validates `code` as exactly 6 digits and `factorId` as a UUID.
- `types.ts` (`UpdateProfileSchema`): `contact_number` gains a phone regex (max 30) and the schema
  is now `.strict()` (mass-assignment guard). `ChangePasswordSchema` caps `current_password` /
  `new_password` at 128 chars and the three key-material hex fields; `RegenerateRecoveryKeySchema`
  caps its three `recovery_*` fields and is `.strict()`.
- `ProfileCard.svelte` / `ChangePasswordCard.svelte` / `RecoveryKeyCard.svelte`: `maxlength`
  attributes aligned with the schemas.
- Tests: new `page.server.test.ts` (3) covering updateProfile markup rejection + clean pass-through;
  new `types.test.ts` (10) covering length/format/strict validation.

### Client/[id] input-injection guard + validation hardening (2026-09-07)

The client detail edit action (`saveClient`) now rejects + audits hostile markup and the
update schema gains per-field length caps and format checks:

- `+page.server.ts` (`saveClient`): added a `firstMarkupField` scan over all 11 free-text
  fields (`first_name`, `last_name`, `middle_name`, `email`, `mobile_number`, `nationality`,
  `company_name`, `company_address`, `tin`, `business_style`, `registered_address`) before any
  DB write. On detection it writes an `Input Injection Attempt` audit entry (warning) and
  returns `fail(400)`. Actor + IP are resolved once up front and reused by the audit trail.
- `types.ts` (`UpdateClientSchema`): shared `nullableText(max)` helper adds `.trim()` +
  `.max()`; `email` (max 254 + format), `mobile_number` (max 40 + phone regex), and `tin`
  (max 30 + charset) gain `.refine()` checks; the schema is now `.strict()` (mass-assignment
  guard, matching `UpdateApplicationSchema`).
- `ClientDetailSections.svelte`: `maxlength` aligned with the schema on every edit input
  (names 100, email 254, nationality 100, company_name/business_style 200, addresses 500,
  tin 30).
- Tests: new `page.server.test.ts` (3) covering saveClient markup rejection + clean
  pass-through; new `update-client.test.ts` (8) covering length/format/strict validation.

### Application/[id] input-injection guard + URL/length hardening (2026-09-07)

The application detail edit action (`saveApplication`) now rejects + audits hostile markup in
its free-text fields, and the update schema gains URL-scheme + per-item length validation:

- `+page.server.ts` (`saveApplication`): added a `firstMarkupField` scan over
  `title_of_invention`, `application_number`, `remarks`, `ipophil_link`, and every
  `inventor_names[i]` / `contact_details[i]` before any DB write. On detection it writes an
  `Input Injection Attempt` audit entry (warning) and returns `fail(400)`. Actor + IP are
  resolved once up front and reused by the audit trail.
- `types.ts` (`UpdateApplicationSchema`): `inventor_names` / `contact_details` items capped at
  `.max(200)`; `remarks` gains `.trim()`; `ipophil_link` now requires an http(s) URL
  (rejects `javascript:` / `data:`).
- `ApplicationDetailSections.svelte`: `maxlength` aligned with the schema (title 500,
  application_number 100, inventor/contact 2000, ipophil_link 2000, remarks 5000).
- Tests: new `page.server.test.ts` (4) covering saveApplication markup rejection + clean
  pass-through; `application-update.test.ts` +3 (array item cap, URL scheme, remarks trim).

### Timeline input-injection guard + length caps (2026-09-07)

`/application/timeline` now blocks + audits hostile markup in its two free-text write
actions and aligns UI length caps with the server schema:

- `+page.server.ts`: added a shared `rejectInjectedMarkup()` helper (mirrors the
  invoices/new guard) and applied it to `saveRemarks` (`remarks`) and `addTask`
  (`title`, `description`). On detection it writes an `Input Injection Attempt`
  audit entry (warning) and returns `fail(400)`.
- `types.ts`: `SaveTimelineRemarksSchema.remarks` gained `.trim()` (max 5000 unchanged).
- `RemarksEditor.svelte`: `maxlength={5000}` on the remarks textarea (was missing).
- `TimelineToolbar.svelte`: `maxlength={100}` on search (matches `parseTimelineQuery`'s
  `.slice(0, 100)`).
- Tests: new `page.server.test.ts` (5) covering saveRemarks + addTask injection
  rejection and clean-input pass-through.

### Input-injection guard + audit logging (2026-09-07)

Svelte already auto-escapes interpolated text (no `{@html}` anywhere, so stored markup can't
execute), but the intake form now also **blocks** hostile HTML/script input outright and
**audits** the attempt.

- New `src/lib/utils/input-injection.ts`: shared detector `containsMarkup()` / `markupKind()` /
  `firstMarkupField()`. Flags HTML tags, `javascript:` URIs, inline event handlers
  (`onerror=`, `onclick=`, …), and HTML comments/CDATA. The tag regex is tuned so plain text
  like `a < b`, `1 < 2`, or `x < y > z` is **not** falsely flagged — only actual tag-shaped
  markup is.
- `src/routes/(admin)/new-filing/+page.server.ts`: before any DB write, the submit action scans
  every string field (client names/email/phone/nationality/company, title, remarks, inventors,
  contacts). On detection it returns `fail(400)` and writes an audit entry —
  `eventType: 'Input Injection Attempt'`, `severityLevel: 'warning'`, with actor name + field +
  markup kind + truncated snippet + client IP.
- `src/lib/features/forms/types.ts` (`getStepIssues`): client-side wizard validation flags the
  same markup, so Continue/Submit is gated with inline errors in `StepErrorSummary`.
- `ApplicationStep.svelte`: added `id="inventor_names"` / `id="contact_details"` anchors for
  error-summary focus.
- Tests: `input-injection.test.ts` (9) + 3 new injection cases in `types.test.ts`.
- `/users/add` invite: the `inviteUser` action now runs the same `firstMarkupField` scan over
  `first_name` / `middle_name` / `last_name` / `email` / `contact_number` / `address` before
  inviting, writes an `Input Injection Attempt` audit entry, and returns a `400` superforms
  message. `AddUserFormSchema` gained `.trim()` + max lengths + a phone regex (aligned with
  `UpdateUserSchema`). Covered by `page.server.test.ts` (2 tests).

### New-filing input hardening (2026-09-07)

- File upload: `MAX_FILES_PER_INTAKE = 50` and the 20 MiB per-file gate enforced in `addFiles()`
  with toasts; `accept` allow-list added to the dropzone input.
- Server: `client_id` verified to exist + not archived, and `type_of_invention_id` verified
  against the lookup (clean `400` instead of a raw FK/500).
- Length/array alignment: `MAX_INVENTORS` / `MAX_CONTACT_DETAILS` (= 50) extracted into the
  schema and UI guards; title max aligned to 500; remarks `maxlength={5000}`.

### Invoices input-injection guard (2026-09-07)

- `/invoices/new`: both server actions now run the shared `firstMarkupField` scan before any
  DB write and audit attempts. `createInvoice` scans `invoice_number`, `notes`, and every
  `line_items[].description`; `updateClientTin` scans `tin`. On detection it returns
  `fail(400)` and writes an `Input Injection Attempt` audit entry (warning, actor + field +
  kind + snippet + IP). UUID/date fields are already schema-constrained. Covered by
  `page.server.test.ts` (4 tests).

## Active Decisions

- **Tech stack**: Locked — SvelteKit 2 + Svelte 5 (runes) + Supabase + Rust/WASM.
- **Encryption**: AES-256-GCM + X25519 ECDH + Argon2id; decrypted private keys and DEKs stay
  strictly inside WASM memory (`zeroize`), JS never handles raw keys.
- **Database**: `private` + `api` two-schema design (tables in `private`, SECURITY INVOKER
  views/functions in `api`).
- **File integrity remediation**: resolution never edits `file_ledger`, `original_hash`, or
  `current_version`. Quarantine is a findings status enforced in storage/revision policies;
  restore replaces only the current version's ciphertext after revalidating path/version/hash.
- **UI**: shadcn-svelte + Tailwind CSS 4.
- **Scope**: employee-only — no client-facing portal.
- **Root account**: Designed (see `memory-bank/rootAccount.md`) — a singular, irremovable
  governance authority above System Admin. Implemented as a `private.root_accounts` marker
  on an ordinary System Admin login (not a new role); invisible on `/users`; full
  app-level superuser with zero-knowledge preserved (no god key); one-time handover
  bootstrap via service-role runbook; MFA/TOTP mandatory with no bypass; audit append-only
  even for Root. **System Admin immunity (D9)**: no one below Root can demote, archive, or
  delete a System Admin — Root alone governs admins. **RC-1…RC-7 shipped
  2026-09-17** (marker + immunity migration `20260917000001_root_account_foundation.sql`;
  invisible-Root migration `20260917000002_root_account_invisible.sql`; RC-3 adds fresh
  step-up + distinct root audit events in the `/users` + `/users/[id]` actions; RC-4 one-time
  bootstrap + `root_account_bootstrap` migration; RC-5 step-up enforcement delivered by RC-3;
  RC-6 `canGovernStatus` governance UI; RC-7 audit event rendering + docs). **Corrected
  2026-09-18** after the first live session: the fresh step-up marker is now factor-neutral and
  issued by *every* second-factor success (TOTP verify, TOTP enrolment, email code) — previously
  only the email path issued it, so Root could never govern a System Admin when signing in with
  an authenticator app; and Root's own role renders as "Root Account" (navbar + account
  settings) via `roleDisplayLabel(role, isRoot)`.

## Resolved Decisions

- Argon2 pepper kept as an env-based server secret (not hardcoded in source).
- New Supabase project `dmvault` (not reusing novault).
- `private` + `api` schema architecture — fixes filechain's 22 SECURITY DEFINER views, `anon`
  `auth.users` exposure, 10 anon-callable SECURITY DEFINER functions, and 20+ `USING (true)`
  RLS policies.
- Feature-colocation (`$lib/features/<domain>/`), server-only `$lib/server/`, `$lib/shared/`
  for cross-domain UI; size budgets (pages ≤150 lines, components ≤300 lines, mandatory
  `page.svelte.ts` for stateful pages).
- Full cutover replacement of filechain/novault.

## Next Steps

- Security hardening plan: `memory-bank/securityHardeningPlan.md` — in-memory rate limiter
  shipped 2026-10-23; remaining: Rust crypto unit tests, WASM hardening.
- CI/CD (GitHub Actions → Vercel).
- E2E (Playwright) coverage; WCAG 2.2 AA audit; performance tuning; production monitoring.
- Extend the injection guard to staged `file.name` values (already-saved tainted rows in
  `client_profiles` / `ip_applications` were optionally scrubbed).
- Extend the daily integrity scan to historical version blobs (`{file_id}/{n}`), not just the
  current `storage_path`; optionally add backup-database hash comparison.
