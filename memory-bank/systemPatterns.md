# DMVault — System Patterns

## Architecture Overview

DMVault follows a **client-side encrypted, server-mediated** architecture:

```
┌─────────────────────────────────────────────────────────┐
│                     Browser (Client)                      │
│  ┌─────────────┐  ┌──────────────┐  ┌─────────────────┐ │
│  │  SvelteKit   │  │  Rust WASM   │  │  Supabase JS    │ │
│  │  Frontend    │  │  Crypto      │  │  Client         │ │
│  │  (UI/Forms)  │  │  Module      │  │  (Auth/Data)    │ │
│  └──────┬───────┘  └──────┬───────┘  └────────┬────────┘ │
│         │                  │                    │          │
│         │    All crypto    │    HTTPS only      │          │
│         │    happens here  │    (ciphertext)    │          │
└─────────┼──────────────────┼────────────────────┼──────────┘
          │                  │                    │
          ▼                  ▼                    ▼
┌─────────────────────────────────────────────────────────┐
│                   Supabase (Server)                       │
│  ┌──────────────┐  ┌──────────────┐  ┌────────────────┐ │
│  │  Auth        │  │  Postgres    │  │  Storage       │ │
│  │  (JWT+MFA)   │  │  (RLS+api)   │  │  (Encrypted    │ │
│  │              │  │              │  │   Blobs)       │ │
│  └──────────────┘  └──────────────┘  └────────────────┘ │
│                                                         │
│  Server NEVER sees: plaintext files, private keys,      │
│  DEKs in plaintext, or user passwords                    │
└─────────────────────────────────────────────────────────┘
```

## Encryption Architecture

### Key Hierarchy

```
User Password ──► Argon2id(+salt) ──► KEK (Key Encryption Key)
                                         │
                                         ▼
                                    Encrypts ──► X25519 Private Key (Master Key)
                                         │
                                         ▼
                                    Stored in DB (encrypted_private_key + nonce + salt)

Recovery Key ──► Argon2id(+recovery_salt) ──► Recovery KEK
                                                  │
                                                  ▼
                                             Encrypts ──► Same X25519 Private Key
                                                  │
                                                  ▼
                                             Stored in DB (recovery_encrypted_private_key)
```

### File Encryption Flow (Hybrid: X25519 ECDH + AES-256-GCM)

```
1. Generate random DEK (Data Encryption Key) — 32 bytes
2. Encrypt file with DEK using AES-256-GCM → encrypted_file + file_nonce
3. For each recipient:
   a. Generate ephemeral X25519 key pair
   b. ECDH(ephemeral_secret, recipient_public_key) → shared_secret
   c. Encrypt DEK with shared_secret using AES-256-GCM → encrypted_dek + dek_nonce
   d. Store: { user_id, encrypted_dek, dek_nonce, ephemeral_public_key }
4. Compute SHA-256 hash of original file for integrity verification
```

### File Decryption Flow

```
1. Recipient provides password → derive KEK → decrypt X25519 private key
2. ECDH(recipient_private_key, ephemeral_public_key) → shared_secret
3. Decrypt DEK with shared_secret → DEK
4. Decrypt file with DEK → plaintext file
5. Verify SHA-256 hash matches original_hash
```

### File Re-Sharing (DEK Re-encryption)

When sharing an existing file with a new recipient, the file itself is NOT re-encrypted.
Only the DEK is re-encrypted for the new recipient:

```
1. Sharer decrypts their own private key (password → KEK → private key)
2. ECDH(sharer_private_key, original_ephemeral_public_key) → shared_secret
3. Decrypt DEK with shared_secret → DEK (in memory only)
4. Generate new ephemeral key pair
5. ECDH(new_ephemeral_secret, target_public_key) → new_shared_secret
6. Encrypt DEK with new_shared_secret → new_encrypted_dek
7. Store new DEK entry for target recipient
```

### Key Isolation & WASM Boundary (Zero-Knowledge Rule)

To prevent key leakage to JavaScript heap memory (V8) where memory zeroization is impossible:
- **No Unencrypted Keys in JS**: Decrypted X25519 private keys and Data Encryption Keys (DEKs) **NEVER** leave WebAssembly memory into JavaScript strings or byte arrays.
- **WASM Encapsulation**: Master key decryption, file decryption, and DEK re-sharing execute entirely within WASM using Rust's `zeroize` crate to wipe memory on drop.
- **Opaque Vault Handles & Wiping**: The JS frontend holds only opaque session state (e.g. `is_unlocked: boolean`). An explicit `lock_vault()` / WASM memory scrub export is called on session logout/timeout.

### WASM Module Exports

| Function                                                    | Purpose                                                               |
| ----------------------------------------------------------- | --------------------------------------------------------------------- |
| `encrypt_master_key(input)`                                 | Create X25519 key pair, encrypt private key with password-derived KEK |
| `encrypt_master_key_with_recovery(input)`                   | Same + recovery key wrapping                                          |
| `unlock_vault(password, salt, encrypted_key, nonce)`        | Decrypt private key into WASM memory; returns opaque status handle   |
| `lock_vault()`                                              | Zeroize WASM vault memory and scrub active session keys               |
| `encrypt_file(file_data, recipient_public_key)`             | Single-recipient file encryption                                      |
| `encrypt_file_multi(file_data, recipients[])`               | Multi-recipient file encryption                                       |
| `decrypt_file_in_vault(file_context)`                      | Decrypt file using in-WASM private key; zeroizes DEK after use        |
| `re_encrypt_dek_for_recipient(input)`                       | Re-share DEK for new recipient inside WASM                            |
| `hash_file(data)`                                           | SHA-256 integrity hash                                                |

## Authentication & Session Management

### Two-Tier Auth Strategy (`hooks.server.ts`)

```
Every Request
     │
     ▼
┌─────────────────────┐
│ 1. Create Supabase  │  Reads auth cookies, builds server client
│    Server Client    │
└────────┬────────────┘
         │
         ▼
┌─────────────────────┐
│ 2. Fast JWT Check   │  getSession() — LOCAL only, no network call
│    (Route Guard)    │  Used for: redirect decisions
└────────┬────────────┘
         │
         ▼
┌─────────────────────┐
│ 3. Route Matching   │  protectedRoutes → require session
│                     │  authRoutes → redirect if logged in
│                     │  mfaRoutes → exempt from auth redirect
└────────┬────────────┘
         │
         ▼
┌─────────────────────┐
│ 4. Account Status   │  For a local session on a guarded/auth/MFA route:
│    (archived gate)  │  get_my_profile → archived ⇒ signOut + /login
│                     │  unavailable ⇒ log + continue (fail open)
└────────┬────────────┘
         │
         ▼
┌─────────────────────┐
│ 5. MFA Enforcement  │  Check AAL level for protected routes
│    (if protected)   │  aal2 required → redirect to /login/verify-2fa
│                     │  no factors → redirect to /login/setup-2fa
└────────┬────────────┘
         │
         ▼
┌─────────────────────┐
│ 6. Resolve Request  │  safeGetSession() available but NOT called
│                     │  Loaders/actions call it explicitly when needed
│                     │  (getUser() + active-account check, cached per request)
└─────────────────────┘
```

### Archived Accounts (2026-10-22)

`private.user_profiles.is_active = false` is the archive flag. It is authoritative at
**every** layer:

- **App shell** — `hooks.server.ts` caches `locals.getAccount()` (the new
  `account-status` helper, reading `api.get_my_profile` because that RPC is not filtered by
  `is_active`). A definite `archived` verdict signs the session out globally (clears cookies,
  revokes refresh tokens) and redirects to `/login`; the plain login page renders after the
  cookies are cleared. `safeGetSession()` repeats the check for API/landing callers. A lookup
  failure (`unavailable`) is **not** treated as archived: it fails open and logs, because the
  GoTrue ban and the RLS gate still enforce.
- **Login** — `/login` checks the status after the password succeeds and before MFA; an
  archived account is audited (`Archived Account Login Blocked`) and gets the same generic
  401 as a bad password.
- **Auth server** — every `is_active` write (`/users` + `/users/[id]` `setUserStatus`,
  `/users/[id]` `saveUser`) mirrors the flag into GoTrue via
  `auth.admin.updateUserById({ ban_duration })`, so direct sign-in and refresh are refused.
- **Database** — `private.has_permission()` returns false for an inactive/missing profile
  **before** the System Admin bypass; `private.get_my_permissions_impl()` returns `{}`;
  `private.current_user_role()` returns NULL (so role clauses in `ip_applications` /
  `file_dek` cannot match); the storage rollback-delete policy, the
  `is_file_uploader`/`has_file_dek` DEK clauses, and `audit_logs_insert` require an active
  profile. A still-valid access token therefore cannot read permission-gated data or storage
  blobs directly through PostgREST/Storage, re-share a DEK for a file it uploaded, or forge
  audit entries.

### New-IP Login Detection (2026-10-22)

`recordSuccessfulLogin()` (`$lib/server/services/login-security.ts`) is the single
successful-sign-in seam for `/login/verify-2fa`, `/login/verify-email`, and `/setup`.
Before writing the standard `Logged In` entry it reads the actor's most recent prior
`Logged In` row from `api.audit_logs` (RLS `audit_logs_select_own` scopes the read to
the caller). A different IP appends a `Login From New IP` warning with an
`IP Address` old/new diff, then fans out an in-app notification and a Resend email to
the account owner. The first-ever login is a silent baseline.

- **No new table** — the append-only audit trail is the IP history; `idx_audit_logs_actor`
  backs the lookup.
- **Fail-open** — lookup, audit-insert, notification, and email failures are logged and
  never block the sign-in. The standard `Logged In` row is written regardless.
- **No GeoIP on the login path** — `/audit-logs` already enriches `ip_address` with the
  location label on read; the email/notification show the raw IPs.
- `Login From New IP` is in `SECURITY_EVENT_TYPES` (personal Security feed) and, because
  it is `warning`, automatically appears in the reports integrity `security_alerts` list.

### Rate Limiting (2026-10-23)

`$lib/server/services/rate-limit.ts` is a **per-instance token bucket** wired into
`hooks.server.ts` after the local JWT read and **before** the account-status/MFA gates.

- **Buckets** (first match wins): `auth` 60 / 10 min (`/login`, `/forgot-password`,
  `/reset-password`, `/setup`, `/auth`), `api` 120 / 1 min (`/api/`), `mutation` 60 / 1 min
  (non-GET/HEAD/OPTIONS), `page` 600 / 1 min (everything else).
- **Keying** — authenticated requests use `user:<uuid>` (one office NAT cannot exhaust the
  team's budget); anonymous requests use `ip:<address>` (`::1` normalized to `127.0.0.1`,
  `unknown` when the adapter cannot supply an address).
- **Skips** — `/_app`, `/favicon.ico`, `/robots.txt`, static file extensions (excluding
  `.json`, because SvelteKit data requests end in `__data.json`), `/api/cron/*`, OPTIONS, HEAD.
- **Responses** — every limited response carries `X-RateLimit-Limit`, `X-RateLimit-Remaining`
  and `X-RateLimit-Reset` (via `event.setHeaders`); a 429 adds `Retry-After` and
  `Cache-Control: no-store` and is JSON for `/api/*` or a JSON `Accept`, plain text otherwise.
- **Memory safety** — hard cap of 10,000 keys; a lazy sweep every 256 consumes drops fully
  refilled buckets, then the oldest insertion-order key is evicted.
- **Fail open** — any limiter error allows the request and logs at most once per minute.
- **Caveat** — the Map is per serverless instance: it resets on cold start and does not
  coordinate across Vercel instances. It is a **flood gate**, not a global limiter. The
  DB-persisted login lockout (`private.login_attempts` + `api.pre_check_login_lockout` /
  `api.process_failed_login`) remains the authoritative credential-stuffing defense.

### IP Blocking (2026-10-31)

An app-layer **soft gate** for abusive or compromised IPs, driven from the audit trail.

- **Write path** — `/audit-logs` details sheet → "Block IP Address" confirmation dialog →
  `?/blockIp` action. The action requires `audit_logs.view` + `security.ip_block`, resolves the
  caller's IP for the self-block guard, and calls
  `api.block_ip(p_log_id, p_actor_ip, p_reason, p_expires_at)`. The target IP is resolved from
  the audit row inside the RPC, never trusted from the client. The RPC returns a status
  (`blocked`, `already_blocked`, `self_ip`, `no_ip`, `invalid_ip`, `not_found`,
  `invalid_expiry`, `invalid_reason`) and writes a `Blocked IP Address` warning atomically.
- **Management page** — `/system/security` (sidebar **Security**, `security.view`) lists active
  blocks via `api.list_blocked_ips` (DEFINER impl gated on `security.view`; resolves the blocker
  display name through `private.user_profiles`/`auth.users`) and unblocks through `?/unblockIp` →
  `api.unblock_ip(p_block_id, p_actor_ip)`. That action requires `security.ip_unban`, deletes the
  row by id (row-count guarded against concurrent unblocks), writes an `Unblocked IP Address`
  notice with the old IP/reason/expiry diff, and invalidates the 30 s pre-auth cache on the
  current instance.
- **Data** — `private.blocked_ips` (`inet`, unique, `reason`, `blocked_by`, `source_log_id`,
  `created_at`, nullable `expires_at`); `api.blocked_ips` is the security-invoker read view
  (active rows only). RLS SELECT requires `security.ip_block`; the management list uses the
  `security.view`-gated DEFINER RPC instead. Writes are RPC-only.
- **Permission** — `security.view`, `security.ip_block`, and `security.ip_unban` are seeded in
  the `Security` category but **granted to no role**: only System Admins see them through the
  `has_permission` bypass. Per-user and role grants remain available on
  `/users/[id]/permissions`.
- **Hook** — `hooks.server.ts` checks the denylist before the Supabase client/session read.
  `$lib/server/services/blocked-ip.ts` caches the active list per instance for 30 s (service-role
  read of `api.blocked_ips`), prefers a stale list on refresh failure, and fails open with no
  cache. A blocked page request redirects to `/blocked`; a blocked `/api/*` request gets a JSON
  403. `/_app`, static assets, `/blocked`, `/favicon.ico`, `/robots.txt`, and `/api/cron/*` are
  exempt so the blocked page renders and cron keeps working.
- **Self/NAT guard** — the RPC rejects the caller's current IP, NULL IPs, and loopback. The
  confirmation dialog warns that an office NAT/school/carrier IP affects everyone behind it.
- **Not a security boundary** — the browser talks to Supabase (GoTrue/PostgREST/Storage)
  directly, so this gate only covers the SvelteKit app origin. Account suspension (archive +
  GoTrue ban) remains the enforceable control for authenticated actors. Vercel Firewall would be
  the edge layer for a hard block.
- **Wording** — the UI and future audit entries use "Block"; historical `Banned IP Address` rows
  are untouched because the audit trail is append-only (the filter therefore exposes both
  values).

### File Integrity Findings (2026-11-01)

Resolution surface for the daily ciphertext scan. The scan history remains immutable; the
mutable queue is the new `private.file_integrity_findings` row per file.

- **Queue** — scanner upserts active findings (`open`/`quarantined`/`restoring`) and
  auto-resolves `open`/`restoring` findings when a later scan verifies; quarantined findings
  stay until an admin releases them. Detection count increments every scan that still finds the
  issue. The migration backfilled from the latest completed scan per file.
- **Investigation** — modal fuses recorded `encrypted_hash`/`original_hash`, live ciphertext
  SHA-256 (browser, no keys), decrypted plaintext hash + AES-GCM result (WASM, client-only),
  and the current ledger block/chain. `features/security/investigation.ts` is pure and
  conservative: broken chain > failed authenticated decryption > plaintext mismatch >
  ciphertext-only changes. Backup comparison hashes the snapshot ciphertext in
  `restore-file.yml` (`check` mode) and records `private.file_integrity_backup_checks`.
- **Enforcement** — `private.is_file_quarantined(file_id)` (DEFINER) gates storage reads,
  blob uploads, the revision RPC and ledger appends. Normal vault users are blocked; a reviewer
  with `security.view` + `files.download` can still read the blob as evidence. Vault rows show a
  Quarantined badge and suppress download/revision/share.
- **Restore** — `restore-file.yml` (`restore` mode) derives path/hash server-side, re-validates
  `file_metadata` (version/path/`encrypted_hash`) before and after upload, verifies the uploaded
  object's SHA-256, then resolves the finding + writes `Restored File From Backup`. Never touches
  `file_ledger`, `original_hash`, or `current_version`; a newer revision aborts.
- **Permissions** — `security.file_quarantine`, `security.file_restore`,
  `security.file_resolve` (Security category, no role grants; System Admin bypass).
- **Chain safety** — ledger blocks sign `file_hash` (plaintext at that revision), not
  `encrypted_hash`. Changing `encrypted_hash`, quarantining, or restoring the same version's
  exact bytes leaves every block intact. Do not edit `original_hash` or ledger rows; an older
  version can only become current through a new revision.

### Route Protection

| Route Group | Auth Required | MFA Required | Notes                                          |
| ----------- | ------------- | ------------ | ---------------------------------------------- |
| `(landing)` | No            | No           | Public pages: login, register, forgot-password |
| `(admin)`   | Yes           | Yes (AAL2)   | Staff back-office (employee-only)              |
| `api/`      | Varies        | Varies       | Individual endpoint checks                     |

## Database Patterns

### Schema Design: `private` + `api` (Chosen Architecture)

DMVault uses a **two-schema architecture** for maximum security:

```
┌─────────────────────────────────────────┐
│  private (NOT exposed to Data API)      │
│  ─────────────────────────────────────  │
│  All tables live here. PostgREST        │
│  cannot reach this schema at all —      │
│  even if RLS is misconfigured.          │
└─────────────────────────────────────────┘
                   │
                   │  SECURITY INVOKER views only
                   ▼
┌─────────────────────────────────────────┐
│  api (exposed to Data API)              │
│  ─────────────────────────────────────  │
│  Views + functions only. The ONLY       │
│  attack surface. SECURITY INVOKER       │
│  ensures RLS on private tables applies. │
└─────────────────────────────────────────┘
```

**Why this over `public` + `api` (filechain's approach):**

- `private` schema is unreachable via Data API — eliminates entire class of exposure bugs
- Filechain's 22 `SECURITY DEFINER` views bypassed RLS — `SECURITY INVOKER` prevents this
- Filechain exposed `auth.users` via a view — impossible with this design
- Defense in depth: schema isolation + RLS + grants

**Rules:**

1. ALL tables in `private` schema with RLS enabled
2. ALL views in `api` schema with `WITH (security_invoker = on)` — NO exceptions
3. NO `anon` grants on sensitive views — only `authenticated` and `service_role`
4. `SECURITY DEFINER` functions only when absolutely necessary (e.g. reading RLS-gated
   `private` metadata across boundaries). When exposed via `api`, use the two-tier pattern:
   `private.<fn>_impl()` (`SECURITY DEFINER` in `private` schema, internal `has_permission()` checks) +
   `api.<fn>()` (`SECURITY INVOKER` wrapper in `api` schema). Pins `search_path`,
   `REVOKE ALL FROM PUBLIC`, `GRANT EXECUTE` only to `authenticated` / `service_role`. This keeps
   Supabase Security Advisor 100% clean (zero lint 0029 warnings) while preserving security.
5. NO views exposing `auth.users` — use functions returning only current user's data
6. Revoke default privileges on `public` schema (left empty or for truly public data)
7. Grants bundled in the same migration as the objects they apply to

**Real-time delivery:** Supabase Realtime Postgres Changes don't work through `security_invoker`
views. DMVault uses **Broadcast from database triggers** instead (Supabase's recommended approach
for scalability and security): an AFTER INSERT trigger calls `realtime.send()` onto a private
per-user channel (`user:<id>:notifications`), and Realtime Authorization (RLS on
`realtime.messages`) restricts each subscription to the caller's own topic. Clients receive no
publish permission — only the SECURITY DEFINER trigger can broadcast. First shipped for the
notification panel (`20260802000002_notifications_realtime.sql`).

**Setup SQL:**

```sql
-- Revoke default privileges on public schema
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE SELECT, INSERT, UPDATE, DELETE ON TABLES FROM anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated, service_role;

-- Create schemas
CREATE SCHEMA private;
CREATE SCHEMA api;

-- Expose only 'api' in Dashboard → API Settings → Exposed schemas
GRANT USAGE ON SCHEMA api TO authenticated, service_role;
```

- Singular table names, foreign keys with explicit `ON DELETE` behavior, check constraints
- `inventor_names` / `contact_details` as `JSONB` (not `text[]`) for queryability
- Status fields as proper PostgreSQL ENUMs for type safety
- Indexes on `notifications(user_id, is_read)`, `audit_logs(timestamp, event_type)`

### RLS Patterns

```sql
-- ✅ Correct: Scalar subquery + TO clause + permission check
CREATE POLICY "clients_select" ON private.client_profiles
FOR SELECT TO authenticated
USING (has_permission((SELECT auth.uid()), 'clients.read'));

-- ❌ Wrong: Direct call (re-evaluated per row) + no TO clause + no ownership check
CREATE POLICY "clients_select" ON private.client_profiles
FOR SELECT USING (auth.uid() = user_id);

-- ❌ Wrong: USING(true) — filechain had 20+ of these, bypassing RLS entirely
CREATE POLICY "clients_update" ON private.client_profiles
FOR UPDATE TO authenticated
USING (true) WITH CHECK (true);

-- ✅ UPDATE needs both USING and WITH CHECK (prevents reassigning ownership)
CREATE POLICY "files_update" ON private.file_metadata
FOR UPDATE TO authenticated
USING (uploader_id = (SELECT auth.uid()))
WITH CHECK (uploader_id = (SELECT auth.uid()));
```

### View Security

```sql
-- ✅ Always use security_invoker, querying private tables
CREATE VIEW api.file_metadata
WITH (security_invoker = on) AS
SELECT ... FROM private.file_metadata WHERE is_archived = false;

GRANT SELECT ON api.file_metadata TO authenticated;
GRANT SELECT ON api.file_metadata TO service_role;
-- NO grant to anon for sensitive data

-- ❌ Wrong: SECURITY DEFINER view (filechain had 22 of these — bypasses RLS)
CREATE VIEW api.file_metadata AS
SELECT ... FROM private.file_metadata;
```

### Write Paths vs. Filtered Views (learned the hard way, 2026-09-18)

A filtered view is a **read** convenience, never a write target. `api.user_profiles` ends
`WHERE is_active = true`; an automatically-updatable view only matches rows **visible through
it**, so an `UPDATE ... .eq('user_id', archivedId)` reached **zero rows** — and PostgREST
reports an empty result as *success*, not an error. The action then wrote a success audit entry
and returned `{ success: true }` while the account stayed archived (restore was the visible
failure; archiving worked only because the target was still active, hence visible, at write
time). The same view also fed the audit-log Actor embed, so archived actors silently rendered as
"System".

```sql
-- ❌ write through a filtered view: silently matches nothing for hidden rows
await supabase.schema('api').from('user_profiles')
  .update({ is_active: true }).eq('user_id', id);          -- restore
await supabase.schema('api').from('user_profiles')
  .update({ address: next }).eq('user_id', id);            -- edit an archived profile

-- ✅ a purpose-built RPC writes the base table and reports what it changed
--    (private.<fn>_impl DEFINER with an explicit has_permission guard +
--     pinned search_path; api.<fn> INVOKER wrapper) — RLS/triggers still apply
const { data: changedRows } = await supabase.schema('api')
  .rpc('set_user_status', { p_user_id: id, p_is_active: true });
const { data: changedRows } = await supabase.schema('api')
  .rpc('update_user_profile', { p_user_id: id, …editableFields });
if (!changedRows) return fail(404, { … });   // never log a no-op as success
```

Rules that follow:

- **Distinguish "0 rows changed" from "success".** Any write must surface the affected-row count
  (or a returned row) so the caller can fail loudly when nothing happened. Treat `0` as an error
  path, never as success.
- **Do not reuse a read-filtered view for status/flag writes.** Give the write its own RPC in the
  two-tier pattern; the DEFINER impl may bypass RLS but must re-assert the permission itself, and
  table triggers (`guard_user_governance`) stay the enforcement layer. The same applies to the
  full profile **edit** — `api.user_profiles` is only ever a read surface, so `api.set_user_status`
  (status) and `api.update_user_profile` (every editable profile field) are the write paths, each
  re-asserting its own permission (`users.archive` / `users.edit`).
- **Name resolution must not depend on a filtered view either.** Actor/directory names come from
  the trail/service RPC (`api.list_audit_actors`, which reads `private.user_profiles` directly and
  falls back to the auth email), not from an embed that hides rows.
- **Transport blips are not permission decisions.** Reads that only decorate a page (audit
  vocabularies) go through `$lib/server/supabase/transport.ts` (`withTransportRetry`, transport
  errors only) and log `formatSupabaseError` — a condensed cause line, never the raw undici dump.

### Function Security

```sql
-- ✅ SECURITY DEFINER with pinned search_path (when absolutely necessary)
CREATE FUNCTION api.upload_encrypted_file(...)
RETURNS JSON AS $$ ... $$
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = private, public;

REVOKE ALL ON FUNCTION api.upload_encrypted_file FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.upload_encrypted_file TO authenticated;

-- ✅ Prefer SECURITY INVOKER when possible (RLS applies)
CREATE FUNCTION api.get_my_profile()
RETURNS SETOF private.user_profiles
LANGUAGE sql SECURITY INVOKER
AS $$ SELECT * FROM private.user_profiles WHERE user_id = (SELECT auth.uid()); $$;

GRANT EXECUTE ON FUNCTION api.get_my_profile() TO authenticated;
```

## SvelteKit Patterns

### Route Organization

```
routes/
├── (landing)/          # Public — login, register, password reset
│   ├── login/
│   ├── forgot-password/
│   ├── reset-password/
│   └── setup/
├── (admin)/            # Staff back-office (employee-only, no client portal)
│   ├── dashboard/
│   ├── client/
│   ├── application/
│   ├── files/
│   ├── invoices/
│   ├── reports/
│   ├── users/
│   ├── audit-logs/
│   ├── settings/
│   └── system-health/
└── api/                # API endpoints
    ├── audit-log/
    ├── cron/
    └── ...
```

### Frontend Architecture: Feature-Colocation

DMVault organizes `$lib` by **domain feature**, not by file type. Filechain scattered each
feature across `components/admin/x`, `types/DatabaseTypes.ts`, and 7 overlapping
`utils/file-*.ts` files — DMVault keeps everything about a domain in one folder.

```
src/lib/
├── server/                  # SvelteKit-ENFORCED server-only (build fails if
│   ├── supabase/            #   browser code imports from here)
│   │   ├── server.ts        # cookie-based server client
│   │   └── admin.ts         # service-role client — can never leak to browser
│   ├── queries/             # typed DB query functions (one file per domain)
│   └── services/            # external integrations (email, pdf, audit)
├── features/                # domain-colocated code
│   ├── files/
│   │   ├── components/      # FileTable.svelte, ShareFileDialog.svelte...
│   │   ├── crypto/          # upload.ts, decrypt.ts, integrity.ts, share.ts
│   │   ├── state.svelte.ts  # FilesState class
│   │   └── types.ts         # FileMetadata, FileDek, zod schemas
│   ├── clients/             # (same 4-part shape)
│   ├── applications/
│   ├── invoices/
│   ├── users/
│   ├── audit-logs/
│   └── reports/
├── shared/                  # genuinely cross-domain only
│   ├── components/          # DataTable, Pagination, PhoneInput, ConfirmDialog
│   ├── table.svelte.ts      # TableState<T>
│   └── types.ts
├── shadcn/                  # vendor components (never edit logic)
├── constants/               # routes.ts, navigation.ts, status.ts (split by purpose)
├── utils/                   # generic helpers ONLY (formatter, cn) — no domain code
└── pkg/                     # compiled WASM
```

**Size budgets (enforced in review, not aspirational):**

- `+page.svelte` ≤ ~150 lines — composition only
- Components ≤ ~300 lines — extract snippet/component beyond that
- Page logic lives in companion `page.svelte.ts` from the start, not "when it gets big"

**Naming:** one concept = one name everywhere. Route `files/` → feature `features/files/` →
permissions `files.read` → types `FileMetadata`. No `patenting-client/` vs `client/` splits.
Dead code (empty folders, unused modules) is deleted on sight.

### State Management (Svelte 5 Runes)

```svelte
<script lang="ts">
	// ✅ Correct: Svelte 5 runes
	let { data }: { data: PageData } = $props();
	let searchQuery = $state('');
	let filtered = $derived(items.filter((i) => i.name.includes(searchQuery)));

	// ❌ Wrong: Svelte 4 legacy
	// export let data;
	// $: filtered = items.filter(...);
</script>
```

**State placement ladder (which mechanism for which scope):**

| Scope                       | Mechanism                           | Why                                                          |
| --------------------------- | ----------------------------------- | ------------------------------------------------------------ |
| Server data                 | `load()` → `data` prop → `$derived` | Single source of truth; `invalidate()` just works            |
| Large API payloads          | `$state.raw`                        | Avoid deep-proxy overhead on reassign-only data              |
| Page-local UI state         | Companion class in `page.svelte.ts` | Testable, keeps markup clean                                 |
| Cross-component (same tree) | `createContext`                     | NEVER module-level `$state` — leaks between users during SSR |
| Cross-page shared state     | Context set in `+layout.svelte`     | Scoped to subtree, SSR-safe                                  |

Other rune rules (from svelte-core-bestpractices):

- `$derived` over `$effect`; effects only for external systems (DOM APIs, libraries)
- `{#snippet}` / `{@render}` — never legacy `<slot>`
- `{@attach}` — never `use:action`
- Keyed `{#each}` blocks (unique key, never the index)
- Classes with `$state` fields for shared reactivity — never writable stores

### Form Handling

```svelte
<!-- ✅ Correct: Form actions + use:enhance -->
<form method="POST" action="?/save" use:enhance>
	<input name="title" required />
	<button type="submit">Save</button>
</form>

<!-- ❌ Wrong: Manual fetch -->
<!-- <script>fetch('/api/save', { method: 'POST', ... })</script> -->
```

### Client-Side Filtering

- Read `page.url.searchParams` reactively in the component
- Filter/sort with `$derived`
- Update URL with `replaceState`/`pushState` from `$app/navigation`
- Do NOT parse `searchParams` in `+page.server.ts` load functions

### Server-Search Pickers

When the option set can outgrow the in-memory `EntityCombobox`, back the picker with a debounced
endpoint instead of loading every row into the page:

- `GET /api/reports/clients?q=` (`src/routes/api/reports/clients/+server.ts`) is the reference
  implementation: session check, `verifyPermissions` (`503 ≠ 403`), both `reports.view` and
  `clients.view`, `sanitizeSearchTerm` before the PostgREST `.or()` filter, and a hard result cap.
- Responses are `cache-control: no-store`; the RLS-gated `api.client_profiles` view still scopes
  the rows, so the permission check decides the error and RLS decides the data.
- The client component (`ReportClientPicker.svelte`) debounces 300 ms, aborts stale requests with
  an `AbortController`, renders loading/empty/error + Retry in the dropdown, and keeps a local
  selected value so the choice survives the same-route navigation gap.
- Keep the authoritative selection in the URL (`report=client&client=<uuid>`) and derive the
  displayed client from the loaded report payload; that preserves archived/deep-linked clients the
  active-client search cannot return.

## Root Account (Governance Authority)

Designed 2026-09-17 — full spec in `memory-bank/rootAccount.md` (RC-1…RC-7
implemented 2026-09-17). Pattern summary:

- **Marker, not role.** The break-glass authority is an ordinary System Admin login plus a
  `private.root_accounts` singleton row. This confines Root's extra power to a handful of
  guarded governance endpoints instead of forking `private.has_permission()` and ~38
  `role === 'System Admin'` check sites — the smallest possible attack surface.
- **DB-enforced irremovability.** Singleton partial-unique index (`((true))`), a
  `BEFORE DELETE` guard on the marker, and a `BEFORE UPDATE` guard on `user_profiles`
  rejecting any demote/archive of the root row — no caller can remove Root, including
  service_role (removal is a documented, irreversible maintenance operation only).
- **Invisible authority.** `list_users_impl` excludes Root, so the directory RPC never
  returns it; Root never appears in role pickers or invite flows. The is-root oracle is a
  self-row-only RLS `SELECT` (`root_accounts WHERE user_id = auth.uid()`), usable
  server-side without exposing Root to other users.
- **Zero-knowledge holds.** Root governs accounts and application data — it gets no god
  key and cannot decrypt ciphertext it is not a recipient of. A Root compromise is capped
  at administrative control.
- **System Admin immunity (D9/I10).** No signed-in account below Root can change a System
  Admin's role, archive one, or delete one — the guard is target-based (any non-root actor,
  including User Admins, gets 403 on a System Admin target). Enforced app-side in the
  `/users` + `/users/[id]` actions and, as defense in depth, by `BEFORE UPDATE/DELETE`
  triggers on `user_profiles` for authenticated sessions. Promotion (granting System Admin)
  is unchanged.
- **Governance with fresh step-up.** Root governs System Admins through the standard
  `/users` actions with the RC-1 root exception; when the target is a System Admin the
  action additionally requires a *fresh* second-factor step-up (marker cookie issued within
  the last 10 minutes) and writes an append-only audit entry (`actor_id = root`). The
  step-up marker is **factor-neutral**: *every* second-factor success issues it —
  `/login/verify-2fa` (TOTP verify), `/login/setup-2fa` (first-time enrolment) and
  `/login/verify-email` (email code). This matters because the authenticator-app path reaches
  AAL2 natively and therefore issues nothing itself, so an email-only issuance point left the
  gate permanently unsatisfiable for TOTP users. No dedicated governance RPCs. The audit log
  is append-only for everyone, Root included.
- **Self-labelling.** Wherever the *viewer's own* role is rendered (navbar, `/account/settings`
  profile badge) it goes through `roleDisplayLabel(role, isRoot)`
  (`$lib/features/auth/types.ts`), which returns "Root Account" when the marker is present and
  the stored role otherwise. Permission checks still read the stored role — only the label
  changes.
- **One-time bootstrap.** Created once by `scripts/bootstrap-root.mjs` (invite → promote to
  System Admin → insert marker) through a service-role-only `api.bootstrap_root()` RPC that
  refuses to run twice (atomic inert guard; audits both `Root Bootstrap` and `Root Bootstrap
  Attempt Blocked`). Root's password/recovery key/TOTP are set by Root via the normal invite
  → `/setup` → MFA flow; the vendor never holds them.

## Audit-Log Filtering

`/audit-logs` is the one page where "find the suspicious thing" is the whole job, so its filters
follow a deliberate contract:

- **URL is the state.** Every filter is a query param, so a filtered view is shareable and the CSV
  export re-runs *the same* `parseAuditLogQuery` result across every page. Multi-value dimensions
  use comma-separated keys (`severity=danger,warning`, `event_type=A,B`, `actor=<uuid>,system`);
  a `system` actor sentinel matches `actor_id IS NULL` (automation / cron / break-glass). Boolean
  model is OR within a dimension, AND across dimensions.
- **Dates are half-open instants, anchored to local days.** `from`/`to` are ISO instants applied
  as `timestamp >= from AND timestamp < to`. Because `timestamp` is `timestamptz` but rows render
  in the viewer's local timezone, the *client* converts the picked local day(s) into instants
  (`src/lib/features/audit-logs/date-range.ts`) — filtering on UTC midnights would drift by a day
  for UTC+8 viewers near midnight.
- **Filter vocabularies come from the trail, never the directory.** `api.list_audit_event_types()`
  and `api.list_audit_actors()` read `private.audit_logs` (+ `private.user_profiles` for names) and
  are gated on `audit_logs.view`. Reusing `api.list_users` would both break for an audit-only role
  (`users.view`-gated) and leak the full staff list; event types are ad-hoc strings across dozens
  of migrations, so a curated catalog would drift while a `GROUP BY` cannot.
- **The Actor column renders from that vocabulary, not the row embed.** `AuditLogTable`,
  `AuditLogDetailsSheet` and the CSV export resolve `actor_id → name` via `api.list_audit_actors`
  (threaded from the load as `actorNames`). The PostgREST `user_profiles(...)` embed is only a
  fallback: it resolves through the `is_active = true` `api.user_profiles` view, so archived actors
  lost their row and mis-rendered as "System", while the NULL-named Root showed "Unknown". The RPC
  returns full name → auth email, so only `actor_id IS NULL` (automation/cron/break-glass) reads as
  "System".
- **Chips mirror reality.** Every chip maps 1:1 to a URL param and removing it rewrites only that
  param, so the chip row can never disagree with what the server filtered on.

## Service Layer Pattern

Server-only code lives in `$lib/server/` — SvelteKit fails the build if browser code
imports it. This replaces filechain's flat `$lib/services/` which mixed browser and
service-role code with no guardrail.

```
$lib/server/
├── supabase/
│   ├── server.ts       # Cookie-based server client (for +page.server.ts, hooks)
│   └── admin.ts        # Service-role client — elevated, server-only by construction
├── queries/            # Typed DB query functions, one file per domain
│   ├── clients.ts      #   (called from +page.server.ts load/actions)
│   ├── applications.ts
│   ├── files.ts
│   ├── invoices.ts
│   └── users.ts
└── services/           # External integrations
    ├── email.ts
    ├── pdf.ts          # jsPDF generation
    └── audit.ts        # Audit log writes

$lib/services/          # Browser-safe only (small surface)
└── supabase/
    └── client.ts       # Browser Supabase client (anon key)
```

Browser-side domain logic (crypto orchestration, upload/download flows) lives in the
feature folder (`features/files/crypto/`), not in a global services folder.

## Coding Conventions (Carried Forward)

### TypeScript

- Strict mode, no `any` (use `unknown`)
- `interface` for object shapes, `type` for unions, `enum` for fixed sets
- Always annotate function parameters and return types
- Try/catch for all async operations with meaningful error messages
- JSDoc comments for complex functions

### Security

- Never expose secret keys in client-side code
- All user input validated at trust boundaries
- Parameterized queries only (Supabase client handles this)
- No `SECURITY DEFINER` without pinned `search_path`
- No hardcoded secrets or peppers in source code
- **Permission guards (503 ≠ 403)**: every `api.get_my_permissions()` gate goes through
  `$lib/server/services/permissions.ts` — `verifyPermissions` (full set) / `verifyPermission`
  (single key) / `PERMISSIONS_UNAVAILABLE_MESSAGE`. Why: guards used to destructure only `data`
  (`const { data: permissions } = …`), so a transport failure (undici `ConnectTimeoutError`, DNS
  blip, PostgREST 5xx) resolved `data: null` and read as "verified: denied" — a **403** for an
  unreachable server, which hides the real cause from whoever is on call. Rule: a *successful*
  check that granted nothing still fails closed (**403**); only a *failed* check becomes **503**
  (honest and retryable). Loads call `error(503, …)`, actions `return fail(503, …)` with their
  existing payload key. The `(admin)` layout guard stays deliberately **fail-open**
  (`if (!permError && !canAccessRoute(...))`) so a blip cannot lock every user out. RLS/RPC policies
  remain the enforcement layer — the guard only decides which error the caller sees.
- **Input-injection guard**: reject HTML/script markup in free-text fields at the boundary.
  Svelte auto-escapes output (no `{@html}` anywhere), but hostile input is still blocked and
  audited via `$lib/utils/input-injection.ts` (`containsMarkup` / `markupKind` /
  `firstMarkupField`). Detects HTML tags, `javascript:` URIs, inline event handlers, and
  comments/CDATA. Server actions return `400` and write an `Input Injection Attempt` audit
  entry (`warning`) with actor + field + kind + snippet + IP; the client wizard mirrors the
  check in `getStepIssues` to gate Continue/Submit. The `/users/add` invite action applies the
  same guard (`firstMarkupField`) and `AddUserFormSchema` adds trim/length/phone validation.
  The `/application/[id]` `saveApplication` action applies the same guard to
  `title_of_invention` / `application_number` / `remarks` / `ipophil_link` / `inventor_names[]` /
  `contact_details[]`, and `UpdateApplicationSchema` additionally requires `ipophil_link` to be
  an http(s) URL and caps `inventor_names` / `contact_details` items at 200 chars. The
  `/client/[id]` `saveClient` action applies the same `firstMarkupField` guard to its 11
  free-text fields, and `UpdateClientSchema` adds `.max()` caps, email/phone/TIN format
  checks, and `.strict()` (mass-assignment guard). The `/account/settings` `updateProfile`
  action applies the same `firstMarkupField` guard to its name/contact fields, and
  `UpdateProfileSchema` adds a phone regex + `.strict()`; `ChangePasswordSchema` /
  `RegenerateRecoveryKeySchema` cap password/hex payload lengths, and `verifyMfa` validates
   `factorId` (UUID) and `code` (6 digits). The `/users/[id]` `saveUser` action applies the same `firstMarkupField` guard to `first_name` / `middle_name` / `last_name` / `contact_number` / `address`, and `UpdateUserSchema` is now `.strict()` (mass-assignment guard). The
   `/users/[id]/permissions` `createRole` (`name` / `description`) and the `saveOverrides` /
   `saveRolePreset` `note` fields apply the same `firstMarkupField` guard.
- **Pre-auth input-injection guard (login flow)**: `/login` and `/forgot-password` scan the
  **raw** email field (the request is cloned before `superValidate` consumes it) because any
  string passing `z.email()` can never contain markup — the scan's value is the audit trail,
  not blocking. `$lib/server/services/injection-guard.ts` (`auditEmailInjectionAttempt`) writes
  an `Input Injection Attempt` entry via `insertThrottledInjectionAudit`
  (`$lib/server/services/audit.ts`): actor **NULL** (service client — RLS bypassed for
  `service_role`, FK allows NULL), severity `warning`, one entry per IP per 15-minute window —
  spam beyond the first attempt is still rejected but not re-audited. Responses stay the
  generic invalid-form `400`, so enumeration safety holds. The password field is deliberately
  **not** scanned (legitimate passwords may contain tag-shaped text; the value is hashed by
  GoTrue and never rendered) — it is only length-capped. Auth schemas share
  `PASSWORD_MIN_LENGTH` / `PASSWORD_MAX_LENGTH` (128) / `EMAIL_MAX_LENGTH` (254) constants so
  login, setup and reset can never disagree on the password contract; setup/reset/login schemas
  are `.strict()`. `/login/verify-2fa` and `/login/setup-2fa` validate `code` (`/^\d{6}$/`) and
  `factorId` (`z.uuid()`), matching `/account/settings`.
- **Archived accounts are a security boundary**: `is_active = false` means no session and no
  permissions. `hooks.server.ts` evicts the session (global sign-out + login redirect, with
  the login page allowed to render), `/login` refuses the credentials after verification
  (generic 401 before MFA), the status actions mirror the flag into GoTrue `banned_until`, and
  `private.has_permission` returns false before the System Admin bypass. A failed status
  lookup (`unavailable`) fails open and logs; a definitive `archived` verdict always blocks.

### Testing

- Unit tests: `*.test.ts` with Vitest
- E2E tests: `e2e/*.test.ts` with Playwright
- Non-trivial logic must have at least one runnable check/test

### Ponytail (Lazy Senior Dev)

- YAGNI: Write minimum code that works
- No abstractions unless explicitly requested
- Deletion over addition, boring over clever
- Mark intentional shortcuts with `ponytail:` comments
