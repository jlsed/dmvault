# DMVault — Root Account (Governance Authority)

> **Status: RC-1…RC-7 IMPLEMENTED (2026-09-17).** RC-1…RC-4 are live in
> code and applied to the `dmvault` project (migrations `root_account_foundation`,
> `root_account_invisible`, and `root_account_bootstrap`; local files
> `20260917000001…0003_*.sql`). RC-3 (fresh step-up + distinct root audit events) is
> code-only under `src/lib/server/services/`, the `/users` + `/users/[id]` actions, and
> their unit tests — it also delivers RC-5's step-up enforcement (see below). RC-4 adds the
> one-time `scripts/bootstrap-root.mjs` runbook + the service-role-only bootstrap RPCs. See
> the RC sections below and `progress.md` / `activeContext.md`. RC-6 folded archive/delete
> gating into a `canGovernStatus` helper; RC-7 rendered the Root event types in
> `/audit-logs` and finalised the "Root" label — **the violet crown accent added by RC-7 was
> removed on 2026-09-18** (user decision; the badge only ever applied to 5 event types, so it
> read as inconsistent). The same session fixed Root's archived-account **restore**, which had
> been silently writing zero rows through the `is_active = true` `api.user_profiles` view.

## Why Root Exists

Two gaps forced this design:

1. **Bootstrap deadlock.** The first System Admin cannot be created in-app. Every granting
   path requires an existing System Admin:
   - `handle_new_user` trigger (`20260727000004`) auto-creates every profile as `role = 'User'`.
   - `/users/add` `inviteUser` requires `users.create` **and** `actor.role === 'System Admin'`
     to grant the System Admin role.
   - `/users` `changeRole` / `/users/[id]` require `canEditTargetRole` — System Admin only,
     and never their own account (`src/lib/features/users/profile.ts`).
   - `users.create` is held by nobody below System Admin (System Admin bypasses every check
     in `private.has_permission()`, `20260727000003`).
2. **Break-glass recovery.** The client needs one authority that can never be locked out,
   demoted, archived, or deleted — the account that re-seeds governance when the system
   "goes south."

## Settled Decisions (grilled + user-confirmed 2026-09-17)

| #  | Decision        | Outcome |
| -- | --------------- | ------- |
| D1 | Form            | Standing, **singular**, **irremovable** authority above System Admin (anti-lockout + full superuser) |
| D2 | Superuser scope | Full **application-level** admin access (all admin-panel data). Zero-knowledge preserved: **NO god key** — Root cannot decrypt file content it is not a recipient of. Q1(d) "data access" reconciled with Q5(a) as *metadata/application data*, never ciphertext |
| D3 | Representation  | `private.root_accounts` **marker on an ordinary System Admin login** — NOT a new broadcast role. Minimises the ~38 `role === 'System Admin'` check sites; Root's extra power is confined to a few governance endpoints |
| D4 | Singularity     | Exactly one Root, DB-enforced; created once by the handover runbook; bootstrap path inert afterward |
| D5 | Audit           | Append-only for everyone **including Root**; Root's actions visible in `/audit-logs`, never alterable by Root |
| D6 | Root MFA        | Same TOTP/AAL2 as everyone — **no bypass**. "System went south" rescue = offline service_role runbook, never a weakened login |
| D7 | Visibility      | Root is **not visible on `/users`** (nor any directory / role picker / invite flow) to other staff — user-confirmed 2026-09-17 |
| D8 | Naming          | "Root" (working label; UI/audit copy finalised in RC-7) |
| D9 | Admin immunity  | **System Admins cannot demote, archive, or delete other System Admins** (user-confirmed 2026-09-17 revision — the FIRST implementation chunk, RC-1). That authority belongs to Root alone. Promotion (granting System Admin via invite/changeRole) is unchanged |

## Invariants (must hold after implementation)

1. **I1 — No UI creation/removal surface.** Root can never be invited, created, demoted,
   archived, or deleted through any app path.
2. **I2 — Exactly one, DB-enforced.** Singleton guard on `private.root_accounts` + triggers
   rejecting any DELETE of the root row and any demote/archive of the root user, regardless
   of caller.
3. **I3 — No god key.** A Root compromise yields governance, not client plaintext; blast
   radius is capped at administrative control.
4. **I4 — MFA mandatory, zero bypass.** No code path skips AAL2 for Root.
5. **I5 — Step-up re-auth.** Governance actions (demote/remove a System Admin) require a
   *fresh* just-in-time authentication, so a lingering Root session cannot be abused.
6. **I6 — Immutable, root-visible audit.** Every Root action is append-only logged with
   `actor_id = root` and distinct event types; Root reads history, never edits it.
7. **I7 — Inert bootstrap.** The out-of-band creation path refuses to run if a Root already
   exists and audits the refusal — it cannot be replayed to plant a second Root.
8. **I8 — No third-party credential knowledge.** Root's password/recovery key/TOTP are set
   by Root via the standard invite → `/setup` → MFA flow; the runbook never sees or sets
   them.
9. **I9 — Governance never self-destructs.** Root can demote/remove a System Admin, but
   never itself, and never leaves the system unable to re-seed admins (Root's own System
   Admin role is the re-seed path).
10. **I10 — System Admin immunity.** No signed-in account below Root can change a System
    Admin's role, archive one, or delete one. Root is the sole demoter/remover of System
    Admins; admins can still PROMOTE users to System Admin.

## Current-Code Facts (grounding for RC chunks)

- `private.has_permission()` (`20260727000003`): `role = 'System Admin'` returns true for
  every permission — Root inherits full app access *for free* by holding that role (D3).
- `canEditTargetRole` (`src/lib/features/users/profile.ts`): TODAY a System Admin can change
  another System Admin's role (only self is blocked). RC-1 changes this (D9/I10): the helper
  becomes target-role aware — System Admin targets are governable by Root only.
  `/users` `setUserStatus` (archive) and `deleteUser` gain the same target-role guard
  (today a System Admin/User Admin can archive another System Admin; delete is
  archive-first two-step for everyone).
- `deleteUser` (`/users/+page.server.ts`): `users.delete` gate, self-delete guard,
  archive-first two-step, hard delete via `auth.admin.deleteUser` + name snapshots
  (`20260828000001`).
- `/users/[id]/permissions`: `saveOverrides` / `saveRolePreset` refuse System Admin targets —
  Root stays out of the override system entirely.
- Step-up service exists: `$lib/server/services/step-up.ts` (HMAC-signed, user-bound, 12h
  email-OTP cookie) — reused for I5 with a freshness check.
- Scripts precedent: `scripts/integrity-scan.mjs` (dotenv + service-role + `scripts/lib/`)
  and `createServiceClient()` in `$lib/server/supabase/admin.ts` (`SUPABASE_SECRET_KEY`).
- `audit_logs.actor_id` is nullable (`ON DELETE SET NULL`) — service-role bootstrap entries
  can deliberately carry a NULL/`system` actor.
- `list_users_impl` (`20260803000001`) drives `/users`; RC-2 hides Root at this layer so the
  directory RPC itself never returns the root row.

## Threat Model (root-targeted attacks designed out)

1. No app path can create, grant, demote, archive, or delete Root (I1, I2).
2. Exactly-one is enforced in the DB, so no replay of the bootstrap can plant a second Root
   (I2, I7).
3. No god key — Root compromise does not expose client ciphertext (I3).
4. No MFA bypass — Root cannot be logged into with a password alone (I4).
5. Governance actions demand fresh step-up — stolen session cookies cannot govern (I5).
6. Audit history cannot be rewritten even by Root (I6).
7. Root's credentials are self-chosen; the vendor never holds them (I8).
8. No admin (or admin coalition) can strip another admin's authority or erase an admin
   account — removal of a System Admin requires Root (I10).

## Implementation Plan — RC-1…RC-7

Ordered, independently shippable, each with its own migration/tests. Today (2026-09-17) only
this documentation exists; every chunk below is future implementation work.

### RC-1 — System Admin immunity + Root marker foundation (FIRST implementation chunk)

Delivers D9/I10: nobody below Root can demote, archive, or delete a System Admin, plus the
marker table the root exception needs.

> **Implemented 2026-09-17** (`20260917000001_root_account_foundation.sql` + app guards +
> tests). UI gating is done at the page layer (per-row `canChangeRole` / `canArchive` /
> `canDelete` pass `false` for System Admin rows to non-root actors, and `roleEditable`
> drives the `/users/[id]` role field) rather than inside `UserTableRow` / `ChangeRoleDialog`;
> the server actions remain the enforcement boundary.

- `private.root_accounts (user_id uuid PK REFERENCES private.user_profiles ON DELETE
  CASCADE, created_at timestamptz DEFAULT now())` — RLS enabled.
- **Singleton guard:** partial unique index on a constant expression
  (`CREATE UNIQUE INDEX root_accounts_singleton ON private.root_accounts ((true))`) —
  a second row is impossible for ANY writer, including service_role.
- **RLS:** `SELECT` policy only for `user_id = (SELECT auth.uid())` — doubles as the
  server-side is-root oracle (`row exists ⇒ caller is root`). NO insert/update/delete
  policies for `authenticated`; the marker is written only by the bootstrap runbook via
  `service_role`.
- **Root immutability (unchanged):** `BEFORE DELETE ON private.root_accounts` → raise
  exception; `BEFORE UPDATE ON private.user_profiles` → reject demote/archive of the root
  row from any caller.
- **Immunity guards (the new rule):**
  - App (primary, immediate): `changeRole` and `saveUser` (role change) in `/users` +
    `/users/[id]`, plus `setUserStatus` (archive) and `deleteUser`, reject when
    `target.role === 'System Admin'` UNLESS the caller resolves as root via the oracle.
    The guard is target-based, so it covers User Admin actors too. Existing self-guards
    unchanged; Root also never governs itself.
  - Pure helper: `canEditTargetRole` becomes target-aware (e.g.
    `canGovernTarget(viewer: { id, role, isRoot }, target: { id, role })`); UI
    (`UserTableRow`, `ChangeRoleDialog`, `/users/[id]` role field) hides/disables System
    Admin targets for non-root actors. `profile.test.ts` assertions that a System Admin can
    edit another admin's role are updated to the new rule.
  - DB (defense in depth): `BEFORE UPDATE ON private.user_profiles` also rejects changing a
    System Admin row's `role` away from `'System Admin'` or setting `is_active = false`,
    and a `BEFORE DELETE` trigger rejects deleting a System Admin profile, when the session
    is an authenticated user who is not root. GoTrue-cascade deletes (service_role/GoTrue
    session, `auth.uid()` null) cannot be distinguished server-side, so the hard-delete
    guard lives in the app action (and Root's delete stays the existing two-step).
- **Note:** between RC-1 deployment and the RC-4 bootstrap, no root exists — immunity
  therefore means NO ONE can demote/archive/delete a System Admin in that window (by
  design; promotion still works).
- **Acceptance:** a System Admin (and a User Admin) gets 403 for demote/archive/delete of
  any System Admin target; the root marker holder succeeds; SQL-level guards verified;
  unit tests updated (`profile.test.ts`, `page.server.test.ts`).

### RC-2 — Invisible Root (read paths)

> **Implemented 2026-09-17** (`20260917000002_root_account_invisible.sql`). The directory
> filter and the profile-detail guard are built directly into the two RPC impls, so the
> `/users/[id]` layout's existing `!target → 404` path bounces a direct Root URL for non-root
> callers with no TS logic change and no existence leak. No new unit-testable TS logic — the
> behavior is DB-enforced and was verified live via `pg_get_functiondef` + a security-advisor
> run (no new lint).

- `private.list_users_impl` gains `AND NOT EXISTS (SELECT 1 FROM private.root_accounts ra
  WHERE ra.user_id = up.user_id)` so the directory RPC itself never returns Root (D7).
- `fetchUserProfileDetail` and the `/users/[id]` load return 404/redirect for the root user
  unless the caller IS root; `ChangeRoleDialog` / row actions never target Root.
- Server-side oracle: `SELECT 1 FROM private.root_accounts WHERE user_id = auth.uid()`
  (row exists ⇒ caller is root). Kept in `$lib/server/queries/users.ts`; never exposed to
  the client bundle beyond what actions need.
- **Acceptance:** `/users` never lists Root; direct URL to Root's profile bounces for
  non-root; role pickers unchanged (Root is not a role).

### RC-3 — Root governance exception + step-up + audit (revised — no dedicated RPCs)

> **Implemented 2026-09-17** (code-only; no migration). RC-3 delivered:
> - `src/lib/server/services/step-up.ts`: `verifyFreshStepUpCookie` — authenticates the
>   step-up cookie and requires it to be issued within `GOVERNANCE_STEP_UP_TTL_MS`
>   (10 minutes), on top of the existing 12h `verifyStepUpCookie` (hooks unchanged).
> - `src/lib/server/services/governance.ts`: `hasFreshGovernanceStepUp` +
>   `GOVERNANCE_STEP_UP_DENIAL` (the single server seam the actions call).
> - `/users` + `/users/[id]` actions (`changeRole`, `saveUser`, `setUserStatus`,
>   `deleteUser`): when the RC-1 guard resolves the actor as Root AND the target is a
>   System Admin, the action additionally requires a fresh step-up (else 403) and writes
>   `Root Demoted Account` / `Root Archived Account` / `Root Deleted Account` instead of
>   the generic `Edited Account` / `Archived Account` / `Deleted Account`. Restoring a
>   System Admin is not a demote/remove action and is deliberately NOT step-up gated.
>   8 new/updated unit tests (step-up freshness + per-action step-up rejection).
>
> **Corrected 2026-09-18 (live bug).** The marker was originally issued *only* by
> `/login/verify-email`, but the primary login path is the authenticator app
> (`/login/verify-2fa`), which reaches AAL2 natively and therefore issued nothing — so
> `hasFreshGovernanceStepUp` was permanently false for every TOTP user and Root could
> never govern a System Admin ("Fresh verification is required to govern a System Admin
> account"), with "sign in again" unable to help. The marker is now **factor-neutral**
> (`STEP_UP_COOKIE_NAME = 'dmvault_step_up'`, `issueStepUpCookie` / `verifyStepUpCookie` /
> `verifyFreshStepUpCookie` / `clearStepUpCookie`) and is issued by **every** second-factor
> success: `/login/verify-2fa` (TOTP verify), `/login/setup-2fa` (first-time enrolment) and
> `/login/verify-email` (email code). The 10-minute governance freshness window is
> unchanged. `/logout` still clears it. Regression-pinned by new
> `verify-2fa/page.server.test.ts` + `setup-2fa/page.server.test.ts` suites.

With RC-1's exception built into the ordinary actions, Root does NOT need dedicated
governance RPCs (the earlier `api.demote_system_admin` / `api.remove_system_admin` plan is
dropped): Root uses the standard `/users` row actions — Change Role (one step), Archive
(one step on an active admin), Delete (existing archive-first two-step, deliberately kept
as the two-step safeguard for everyone).

- RC-1 adds the root exception to those actions; this chunk makes it safe to use (I5):
  **fresh step-up** — when the actor is root AND the target is a System Admin, the action
  additionally requires a step-up cookie issued within the last 10 minutes (RC-5), and
  writes audit entries with distinct event types: `Root Demoted Account` /
  `Root Archived Account` / `Root Deleted Account` (I6).
- Non-root actors can never reach this branch (the RC-1 guard rejects first).
- **Acceptance:** root demotes/archives/deletes a System Admin via the standard UI with
  fresh step-up and correct audit rows; without fresh step-up the action fails; non-root
  attempts never reach the exception branch.

### RC-4 — Bootstrap runbook + inert guard

> **Implemented 2026-09-17** (migration `20260917000003_root_account_bootstrap.sql` +
> `scripts/bootstrap-root.mjs`). Because `private` is unreachable via PostgREST and a plain
> `api` view would break D7 (Root invisibility), the marker write is the service-role-only
> RPC pair `api.is_root_bootstrapped()` + `api.bootstrap_root()` (SECURITY DEFINER impl +
> SECURITY INVOKER wrapper, `search_path` pinned, granted to service_role only).
> `api.bootstrap_root()` does the count guard + singleton INSERT + the `Root Bootstrap` /
> `Root Bootstrap Attempt Blocked` audit atomically (NULL actor). The script (dotenv +
> service client) then: reads `is_root_bootstrapped()` (refusing + auditing before any side
> effect on a second run — I7); invites the owner with `inviteUserByEmail` (creates the auth
> user + a `role='User'` profile; reuses an existing user on a partial retry); promotes the
> profile to System Admin (D3); then inserts the marker via `bootstrap_root()`. The operator
> never sets credentials (I8) — the owner finishes `/setup` + `/login/setup-2fa` themselves.
> `scripts/lib/root-bootstrap.mjs` holds the pure arg/format helpers (10 unit tests).
>
> **Hardened 2026-09-18** (first live run). Three faults surfaced when the operator ran the
> runbook for real:
>
> 1. **A network blip aborted the run with no usable message.** The guard read died with
>    `TypeError: fetch failed` — supabase-js reporting an undici
>    `ConnectTimeoutError: … (UND_ERR_CONNECT_TIMEOUT)`, whose real cause it buries in
>    `error.details` / `error.cause`. Every service-role call now goes through
>    `withTransportRetry()` (3 attempts, 2 s/4 s backoff, injectable sleep) — only *transport*
>    failures retry, so a PostgREST verdict is never replayed — and the operator-facing message
>    is built by `buildServiceFailureMessage()`, which **condenses** the undici dump to its
>    cause line and adds a retry hint only for transport failures. The action-link regeneration
>    was also wrapped: a failure *after* the marker write warns and returns the emailed invite
>    instead of throwing away a completed bootstrap.
> 2. **The handover link silently pointed at the site root.** `inviteUserByEmail` was called
>    with `https://dmvconsulting.app/auth/callback`, which is **not** in the project's Redirect
>    URLs allow-list, so GoTrue rewrote `redirect_to` to the Site URL (`…/`). Only
>    `/auth/callback` consumes invite tokens, so the owner would have landed on the landing page
>    and the invite would have looked broken. `buildRedirectRewriteWarning()` now compares the
>    generated link's effective `redirect_to` with `APP_URL` and tells the operator how to fix
>    it. The allow-listed origin is `https://www.dmvconsulting.app` (the apex without `www` is
>    **not** allow-listed — the Site URL host must match), and `APP_URL` is now set to it in
>    `.env`; an unset `APP_URL` triggers `appUrlNotice()` instead of quietly defaulting to
>    localhost.
> 3. `APP_URL` is consumed **once, at module load** and is baked into the invite's redirect, so a
>    bad value cannot be corrected later in the same run — the warnings exist to make that safe.
>    A corrected handover link can be minted at any time with
>    `auth.admin.generateLink({ type: 'invite', email, options: { redirectTo } })`, so hand over
>    the most freshly generated link.
>
> First live run (2026-09-18): marker written for `sedillojohnlawrence@gmail.com`, profile
> promoted to System Admin, `Root Bootstrap` audit at NULL actor, second run refused + audited
> `Root Bootstrap Attempt Blocked` (31 helper unit tests).

- As-built flow:
  1. Inert read guard — refuse + audit `Root Bootstrap Attempt Blocked` if a Root exists.
  2. `inviteUserByEmail(email, { redirectTo })`; regenerate the invite link via
     `generateLink` for out-of-band handover.
  3. Promote the profile to System Admin via a service-role `user_profiles` update.
  4. Insert the marker + audit `Root Bootstrap` atomically via `api.bootstrap_root()`.
- **Acceptance:** second run refuses and audits; root cannot log in until they finish the
  normal setup+MFA flow; vendor never touches credentials.

### Operator playbook — test run vs. live client handover

**A Root can only ever be planted once per project.** `private.root_accounts` carries the
`root_accounts_singleton` unique index on `(true)` *and* the RPC guard, so every later bootstrap is
refused and audited. A **test** Root therefore blocks the **client's** Root on the same project —
the test project cannot be handed over as-is. Two ways to run it for real:

1. **Fresh project per client (recommended).** The test Root stays on the dev project; the client
   gets their own project (migrations applied, buckets/policies recreated), then a single bootstrap
   run with the client's owner address. Nothing to undo and the audit trail starts clean.
2. **Reset and redo on the same project.** `scripts/wipe-data.sql` truncates
   `private.root_accounts` and `auth.users CASCADE` (plus all data) and is documented to be
   followed by "re-bootstrap Root, re-invite staff". For a marker-only reset with no data loss,
   delete the test owner — the FK chain `auth.users(id)` → `private.user_profiles(user_id)` →
   `private.root_accounts(user_id)` is `ON DELETE CASCADE`, so one statement is enough:

   ```sql
   delete from auth.users where lower(email) = '<test-owner@example.com>';
   ```

   The `Root Bootstrap` / `Root Bootstrap Attempt Blocked` audit rows are append-only by design
   (I6) and **survive** the delete — a client handover on a reused project shows the test run
   unless the trail is wiped too.

**Live sequence (operator + client owner):**

| #   | Who      | Step                                                                                                                                                                                                                                                                                      |
| --- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Operator | Confirm no Root yet: `node scripts/bootstrap-root.mjs --email <owner@example.com> --dry-run` → `[dry-run] Would bootstrap Root for …`. A refusal means a Root already exists (reset first, see above).                                                                                        |
| 2   | Operator | Confirm `.env` `APP_URL` is an origin **allow-listed** in the client's project (Authentication → URL Configuration → Redirect URLs, plus the Site URL host) — otherwise GoTrue rewrites the invite to the site root. `generateLink` + checking the effective `redirect_to` is the quick test. |
| 3   | Operator | Get the owner's exact address (a typo is unrecoverable without a reset) and confirm they can finish setup while the invite is live (project email-OTP expiry, 24 h default).                                                                                                               |
| 4   | Operator | Run it: `node scripts/bootstrap-root.mjs --email <owner@example.com>` — 4 success lines + the action link. Transport blips self-retry; if it ends without success, nothing was applied, so just re-run.                                                                                       |
| 5   | Operator | Deliver the printed action link **out-of-band** (in person / a channel that keeps no history), then clear it from the terminal buffer and chat. The Supabase invite email is a convenience copy only — built-in SMTP is rate-limited and often spam-foldered.                               |
| 6   | Owner    | Open the link → `/auth/callback` exchanges the tokens → `/setup`: choose the login password **and save the one-time recovery key** (the password also derives the master-key KEK; the recovery key is the only way back into encrypted files — nobody, including the vendor, can recover it).  |
| 7   | Owner    | Submit → audit `Logged In` + `user_secret` row → redirected to `/login/setup-2fa`, enroll TOTP. A password alone never logs Root in (I4).                                                                                                                                                   |
| 8   | Operator | Verify (below), then re-run the command once to confirm the guard refuses and audits.                                                                                                                                                                                                     |

**Verification — the three rows that prove a completed activation:**

```sql
-- 1. marker + role + confirmation
select u.email, u.invited_at, u.email_confirmed_at, p.role, p.is_active
from private.root_accounts r
join auth.users u on u.id = r.user_id
join private.user_profiles p on p.user_id = r.user_id;

-- 2. setup finished (password + master key + recovery key acknowledged)
select count(*), max(s.recovery_confirmed_at)
from private.user_secret s
join private.root_accounts r on r.user_id = s.user_id;

-- 3. MFA enrolled
select f.factor_type, f.status
from auth.mfa_factors f
join private.root_accounts r on r.user_id = f.user_id;
```

`/audit-logs` should show `Root Bootstrap` (violet crown, NULL actor); Root never appears in
`/users` (D7) yet governs System Admins through that page's row actions with fresh step-up (I5).

**Failure → recovery:**

- Transport failure / `fetch failed` → auto-retried; if the run still fails, **nothing was
  applied** (the message says so) — re-run.
- Invite email never arrives → hand over the printed action link, or mint a fresh one with
  `auth.admin.generateLink({ type: 'invite', email, options: { redirectTo } })`.
- Link expired or already consumed → mint a fresh link; once any admin exists, `/users` →
  Invite Again does it in-app with the live origin.
- Owner lands on the site root, or never reaches `/setup` → `APP_URL` is not allow-listed (the
  runbook now warns about exactly this). Add the origin, then mint a new link.
- `/setup` reports "session expired" → the link was opened after expiry or in another browser;
  mint a new link.
- "Password was set but master key setup failed" → the password changed but the key record did
  not; `/setup` still loads (no `user_secret` row) so the owner can retry the submission.
- Wrong owner address → reset the marker + that user, then re-run; a second Root is impossible by
  design, so this is the only path.

### RC-5 — Step-up enforcement for governance actions

> **Satisfied by RC-3 (2026-09-17 — no separate code needed).** RC-3 shipped
> `verifyFreshStepUpCookie` (10-min issued-at freshness, `GOVERNANCE_STEP_UP_TTL_MS`)
> atop the 12h `verifyStepUpCookie`, plus `hasFreshGovernanceStepUp` /
> `GOVERNANCE_STEP_UP_DENIAL`; `changeRole` / `saveUser` / `setUserStatus` / `deleteUser`
> all gate System Admin targets on a fresh step-up (403 without one, 401 without a session).
> Step-up issuance happens on every second-factor success — `/login/verify-2fa` (TOTP),
> `/login/setup-2fa` (first-time enrolment) and `/login/verify-email` (email code) — so the
> gate works whichever method the Root used (corrected 2026-09-18; see RC-3).
> Covered by `step-up.test.ts` + the users `page.server.test.ts` action tests, plus the
> login-method suites.

- Reuse the step-up cookie (`issueStepUpCookie` / `verifyStepUpCookie`) plus a **freshness**
  requirement for RC-3 actions (e.g. step-up cookie must have been issued within the last
  10 minutes — an issued-at check rather than a widened 12h TTL). Issuance is wired into
  *every* second-factor success, not just the email path (corrected 2026-09-18).
- **Acceptance:** governance action without fresh step-up fails 401/403; with it, proceeds
  to RC-3; covered by unit tests in the actions' `page.server.test.ts`.

### RC-6 — Root governance UI (minimal surface)

> **Implemented 2026-09-17.** The row-action gating on `/users` shipped with RC-1 (per-row
> `canChangeRole` / `canArchive` / `canDelete`); RC-6 folded the archive/delete immunity
> expression into a shared `canGovernStatus` helper in `src/lib/features/users/profile.ts`
> so one helper family drives every governance affordance (`canGovernTarget` for role,
> `canGovernStatus` for archive/delete). Both `/users` (`+page.svelte`) and `/users/[id]`
> (`+page.svelte`) now reference the helper; `profile.test.ts` gained a `canGovernStatus`
> matrix (5 tests). Root's own row still never appears (RC-2), and every action stays behind
> its `ConfirmDialog` with the RC-3/5 fresh step-up enforced server-side.

- On `/users`, the standard row actions (Change Role / Archive / Delete) are ENABLED for
  Root on System Admin rows and hidden/disabled for everyone else (the RC-1 helper drives
  the UI); each action is behind `ConfirmDialog` + the RC-5 step-up gate. Root's own row
  never appears; no new page/nav needed.
- **Acceptance:** non-root staff see no governance affordances (and cannot invoke the
  actions server-side); Root sees them only for other System Admins.

### RC-7 — Audit + tests + docs finalisation

> **Implemented 2026-09-17.** `src/lib/features/audit-logs/event-types.ts` added
> `ROOT_GOVERNANCE_EVENT_TYPES` + `isRootGovernanceEvent()`; `AuditLogTable` and
> `AuditLogDetailsSheet` rendered those event types with a violet "crown" accent so Root's
> actions are the one deliberate, visible trace (D5/D7). `event-types.test.ts` (3 tests)
> pins recognition. The "Root" label is final (D8) — copy already reads "Root account" /
> "Root … Account". Status header, acceptance checklist, and `progress.md` updated.
>
> **Reversed 2026-09-18 (user decision).** The violet accent is **removed** — the special
> badge keyed off *event type*, so a Root **archive** (`Root Archived Account`) looked
> special while a Root **restore**, an edit of a normal user, or a Root export did not; the
> inconsistency read as noise rather than signal. `event-types.ts` + `event-types.test.ts`
> are deleted and both components render `{log.event_type}` plainly. Root's trace is the
> distinct `Root … Account` event-type **text** (D8), which needs no styling. The same live
> session also fixed the audit Actor column (archived actors read as "System", NULL-named
> Root as "Unknown" — see below) and made Root's archived-account **restore** actually work.

- Event types: `Root Bootstrap`, `Root Bootstrap Attempt Blocked`, `Root Demoted Account`,
  `Root Archived Account`, `Root Deleted Account`; verify `/audit-logs` renders them
  (label/icon mapping if the UI special-cases event types).
- Unit tests per chunk (schema guards via integration SQL where feasible, RPC guards,
  action guards, step-up freshness); Playwright E2E for the governance journey can ride the
  later E2E push.
- Finalise UI/audit copy for the "Root" label (D8); update this file's status header and
  `progress.md` per completed chunk.

### Fix — governing an archived account actually writes (2026-09-18)

Root's *restore* of an archived account was the one governance path that could not work:

- `setUserStatus` (both `/users` and `/users/[id]`) wrote `is_active` through `api.user_profiles`,
  a security-invoker view ending `WHERE is_active = true`. An automatically-updatable view only
  matches rows visible through it, so an `UPDATE` can never reach an archived row — the write
  matched **zero rows** and PostgREST reported that as success, so the action logged
  `Restored Account` and returned `{ success: true }` while the account stayed archived. Archiving
  worked only because the target was still active (hence visible) at write time.
- Fixed by `api.set_user_status(p_user_id, p_is_active)` (migration
  `20260918000002_user_status_rpc_and_audit_actor_names.sql`), which writes `private.user_profiles`
  directly behind an explicit `users.archive` guard and returns the affected-row count; the actions
  map `0 → fail(404)` so a no-op can never be audited as success. `guard_user_governance` (RC-1) is
  unchanged and still the enforcement layer for System-Admin immunity (D9/I10) and Root
  immutability — the RPC bypasses only the view filter, never a policy or trigger.
- Root restoring a System Admin remains deliberately **not** step-up gated (it is not a
  demote/remove action), and now also actually restores. `Root Archived Account` / `Root Demoted
  Account` / `Root Deleted Account` event types are unchanged.
- Follow-up (2026-09-18): the **profile edit** path had the same defect. `saveUser` on
  `/users/[id]` wrote every editable field (names, role, contact, address, status) through
  `api.user_profiles`, so editing an archived account — including flipping its Account Status back
  to Active from the form — matched **0 rows** while PostgREST reported success and the action
  audited `Edited Account`. The profile itself still loaded (`get_user_profile_detail` reads
  `private.user_profiles` directly), so the action reached the write and silently no-op'd. Fixed by
  `api.update_user_profile(...)` (migration `20260918000003_update_user_profile_rpc.sql`, same
  two-tier DEFINER impl + INVOKER wrapper, explicit `users.edit` guard, `search_path` pinned,
  returns the row count); `saveUser` maps `0 → fail(404)`. Root's step-up gating in `saveUser` is
  unchanged — demote/archive of a System Admin still requires a fresh step-up, restore is not
  gated — and `guard_user_governance` still rejects a non-Root actor through the RPC.

## Handover Runbook (outline)

1. Deploy DMVault; apply migrations through RC-1.
2. Run `scripts/bootstrap-root.mjs --email <client-owner@example.com>` once (audited, inert
   afterwards).
3. Deliver the invite link to the client's designated security owner out-of-band.
4. The owner completes password + recovery key + TOTP via the normal flows.
5. The owner then uses `/users/add` as a System Admin to invite staff — the bootstrap
   deadlock is resolved by Root, not by the vendor holding credentials.
6. Offline break-glass (if Root ever loses its TOTP device): the client's Supabase project
   owner uses the service_role runbook to send a fresh recovery link — Root's *marker* and
   audit history are untouched; credentials stay self-chosen.

## Acceptance Checklist (whole feature)

- [x] Exactly one Root, DB-enforced (RC-1)
- [x] Root invisible on `/users` + directory RPCs (RC-2, D7)
- [x] Root cannot be demoted/archived/deleted via any app path (RC-1 triggers + RC-2)
- [x] System Admins cannot demote/archive/delete other System Admins — Root only (RC-1, D9)
- [x] Root governs System Admins via the standard actions with fresh step-up (RC-3/5)
- [x] Every Root action audit-logged, append-only (RC-3/4, I6)
- [x] ZK untouched — no key escrow anywhere (I3)
- [x] Root login requires TOTP AAL2 like everyone (I4, no code change needed)
- [x] Bootstrap refuses a second run and audits the refusal (RC-4, I7)

## Open Items

- Naming/label copy finalised as "Root" (D8) — UI + audit text use "Root account" /
  "Root … Account".
- Whether `/system/health` or dashboards should ever surface Root's existence (recommend:
  no — audit log is the sole, deliberate trace).
- E2E coverage for the governance journey (rides the future Playwright push).




