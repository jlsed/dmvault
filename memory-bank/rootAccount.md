# DMVault — Root Account (Governance Authority)

> **Status: DESIGNED — not implemented (2026-09-17).** Documentation only; no code or
> migrations written yet. Implementation is split into RC-1…RC-7 below and tracked in
> `progress.md` / `activeContext.md`.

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

- `scripts/bootstrap-root.mjs` (dotenv + service client, `scripts/` convention):
  1. Count `root_accounts` — if ≥ 1: refuse, print error, write an audit entry
     `Root Bootstrap Attempt Blocked` (service-role insert, NULL actor). (I7)
  2. `admin.auth.admin.generateLink({ type: 'invite', email })` and email/print the action
     link for handover delivery — Root completes `/setup` (own password + recovery key) and
     `/login/setup-2fa` (TOTP) themselves. (I8)
  3. Insert the `private.root_accounts` marker (service-role bypasses RLS; singleton index
     enforces one).
  4. Audit `Root Bootstrap` (NULL actor, service-role insert).
- **Acceptance:** second run refuses and audits; root cannot log in until they finish the
  normal setup+MFA flow; vendor never touches credentials.

### RC-5 — Step-up enforcement for governance actions

- Reuse `verifyEmailMfaCookie`/sendCode, plus a **freshness** requirement for RC-3 actions
  (e.g. step-up cookie must have been issued within the last 10 minutes — add an issued-at
  check rather than widening the 12h TTL).
- **Acceptance:** governance action without fresh step-up fails 401/403; with it, proceeds
  to RC-3; covered by unit tests in the actions' `page.server.test.ts`.

### RC-6 — Root governance UI (minimal surface)

- On `/users`, the standard row actions (Change Role / Archive / Delete) are ENABLED for
  Root on System Admin rows and hidden/disabled for everyone else (the RC-1 helper drives
  the UI); each action is behind `ConfirmDialog` + the RC-5 step-up gate. Root's own row
  never appears; no new page/nav needed.
- **Acceptance:** non-root staff see no governance affordances (and cannot invoke the
  actions server-side); Root sees them only for other System Admins.

### RC-7 — Audit + tests + docs finalisation

- Event types: `Root Bootstrap`, `Root Bootstrap Attempt Blocked`, `Root Demoted Account`,
  `Root Archived Account`, `Root Deleted Account`; verify `/audit-logs` renders them
  (label/icon mapping if the UI special-cases event types).
- Unit tests per chunk (schema guards via integration SQL where feasible, RPC guards,
  action guards, step-up freshness); Playwright E2E for the governance journey can ride the
  later E2E push.
- Finalise UI/audit copy for the "Root" label (D8); update this file's status header and
  `progress.md` per completed chunk.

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

- [ ] Exactly one Root, DB-enforced (RC-1)
- [ ] Root invisible on `/users` + directory RPCs (RC-2, D7)
- [ ] Root cannot be demoted/archived/deleted via any app path (RC-1 triggers + RC-2)
- [ ] System Admins cannot demote/archive/delete other System Admins — Root only (RC-1, D9)
- [ ] Root governs System Admins via the standard actions with fresh step-up (RC-3/5)
- [ ] Every Root action audit-logged, append-only (RC-3/4, I6)
- [ ] ZK untouched — no key escrow anywhere (I3)
- [ ] Root login requires TOTP AAL2 like everyone (I4, no code change needed)
- [ ] Bootstrap refuses a second run and audits the refusal (RC-4, I7)

## Open Items

- Final naming/label copy ("Root" vs "Owner") for UI + audit text (RC-7).
- Whether `/system/health` or dashboards should ever surface Root's existence (recommend:
  no — audit log is the sole, deliberate trace).
- E2E coverage for the governance journey (rides the future Playwright push).




