# DMVault — Progress

## Status: Feature Rebuild Complete — Hardening & Maintenance

### What Works

All admin modules are built and functional: auth (login/2FA/password reset), dashboard,
application list/detail + timeline, zero-knowledge files & client vault, client registry,
intake wizard (`/forms`), users & permissions, invoices, settings (+ backups), reports,
archive, system health, account settings, and audit logs.

### Remaining Work

- CI/CD (GitHub Actions → Vercel)
- E2E (Playwright) coverage; WCAG 2.2 AA; performance tuning; production monitoring

### Recent Milestones

| Date       | Item                                       | Notes |
| ---------- | ------------------------------------------ | ----- |
| 2026-09-18 | Advisor lint 0011 — `search_path` pinned on the last 3 `api.*` functions | Migration `20260918000001_pin_api_function_search_path.sql`: `api.get_audit_log_stats` + `api.get_dashboard_application_stats` / `api.get_dashboard_revenue_stats` (the `20260801000002` wrappers, whose `private.*_impl` halves were pinned but the INVOKER wrappers were not) re-created with `SET search_path = ''` and `REVOKE ALL FROM PUBLIC, anon` / `GRANT EXECUTE TO authenticated`. Also reconciled schema drift — `get_audit_log_stats` had never been captured in a migration and still carried PUBLIC EXECUTE. DB-wide `pg_proc` sweep = no other unpinned function in `api`/`private`; advisor 0011 clear (only the deferred leaked-password warning remains); live RPC call returns JSON. |
| 2026-09-17 | Permission-guard hardening — full sweep (503 ≠ 403) | The invariant moved into `$lib/server/services/permissions.ts` (`verifyPermissions` / `verifyPermission` / `PERMISSIONS_UNAVAILABLE_MESSAGE`) and was applied to **every** conflicted guard — 20 route files / 30 sites, not the 8 earlier listed (also `application`, `application/timeline`, `application/[id]`, `archive`, `client`, `client/[id]`, `files`, `files/[id]`, `invoices/[id]`, `users`, `users/[id]`, `users/[id]/+layout`, `users/[id]/permissions`). Four boolean gate helpers deleted; a successful-but-empty check still fails closed (403), only a *failed* check becomes 503. +45 tests (helper 8, six new guard suites, 503 cases in `invoices/new` + `users/add`), suite 949 green; `svelte-check` 0 errors. |
| 2026-09-17 | Permission-guard hardening (503 ≠ 403)     | A transient Supabase `ConnectTimeoutError` on `/audit-logs` rendered as 403 "Unauthorized access" because `null` permissions were read as "none granted". `+page.server.ts` load + `export/+server.ts` now 503 before the 403 check; layout guard was already fail-open; 2 new tests, suite 904 green. The remaining conflicted guards were swept the same day (see above). |
| 2026-09-17 | Audit-log rich filter surface               | Multi-select severity + event category + actor (incl. "System"), local-day date range with presets, OR-within/AND-across; comma-separated URL keys + half-open `from`/`to` instants; new `api.list_audit_event_types()` / `api.list_audit_actors()` (migration `20260917000004`, applied) gated on `audit_logs.view`; Actor column added; chips extracted to `AuditLogFilterChips`; fixed the Reset-all-sort bug, badge/chip undercount, and `isDefaultView` key misses; 17 new tests, suite 904 green. |
| 2026-09-17 | Audit trail CSV export                     | `/(admin)/audit-logs/export/+server.ts` (GET) exports the whole filtered set (search/severity/event_type/sort) with an `audit_logs.view` gate + `Exported Audit Trail` self-audit; `fetchAuditLogsForExport` pages 1,000/req to a 10,000 cap (`truncated` + `x-audit-truncated` header); pure `features/audit-logs/export.ts` (preamble → header → rows, RFC 4180, `changes` flattening, timestamped filename); `resolveIpLocationsBounded` (pool 10, cap 200) bounds export GeoIP; `AuditLogExportButton` in `AuditLogToolbar`; 19 new tests. Route test files must not use a `+` prefix. |
| 2026-09-17 | Root account RC-7 (audit + tests + docs)  | `src/lib/features/audit-logs/event-types.ts` (`ROOT_GOVERNANCE_EVENT_TYPES` + `isRootGovernanceEvent`); `AuditLogTable` + `AuditLogDetailsSheet` render the Root event types with a violet "crown" accent so Root's actions are the sole visible trace (D5/D7); `event-types.test.ts` (3). "Root" label finalised (D8); status header + acceptance checklist + this file updated. |
| 2026-09-17 | Root account RC-6 (governance UI)         | `canGovernStatus` helper in `src/lib/features/users/profile.ts` now drives the archive/delete affordances alongside `canGovernTarget` (role change) on `/users` + `/users/[id]`, so one helper family governs every row action; `profile.test.ts` +5 tests. No new page/nav: Root sees the actions only against other System Admin rows, non-root sees none. |
| 2026-09-17 | Root account RC-4 (bootstrap runbook)     | Migration `20260917000003_root_account_bootstrap.sql` → applied to `dmvault` as `root_account_bootstrap`. Service-role-only RPCs `api.is_root_bootstrapped()` + `api.bootstrap_root()` (SECURITY DEFINER impl + SECURITY INVOKER wrapper, `search_path` pinned, granted to service_role only): atomic inert guard + marker INSERT + `Root Bootstrap` / `Root Bootstrap Attempt Blocked` audit (NULL actor). `scripts/bootstrap-root.mjs` (dotenv + service client) invites the owner, promotes them to System Admin (D3), then inserts the marker via the RPC; refuses + audits a second run (I7). `scripts/lib/root-bootstrap.mjs` pure helpers; 10 new unit tests; 843 server tests green. |
| 2026-09-17 | Root account RC-5 (step-up enforcement)   | Confirmed already delivered by RC-3 (docs reconciled — no new code). `verifyFreshEmailMfaCookie` (10-min issued-at freshness) + `hasFreshGovernanceStepUp` / `GOVERNANCE_STEP_UP_DENIAL` gate `changeRole` / `saveUser` / `setUserStatus` / `deleteUser` on System Admin targets (403 without a fresh step-up, 401 without a session); covered by step-up + users action tests. |
| 2026-09-17 | Root account RC-3 (fresh step-up + audit)   | Code-only (no migration). `verifyFreshEmailMfaCookie` (10-min freshness atop the 12h step-up cookie) + `$lib/server/services/governance.ts` (`hasFreshGovernanceStepUp` / `GOVERNANCE_STEP_UP_DENIAL`). `changeRole`/`saveUser`/`setUserStatus`/`deleteUser` now require a fresh step-up when Root governs a System Admin (else 403) and write `Root Demoted Account` / `Root Archived Account` / `Root Deleted Account`; restore is not gated. 8 new/updated unit tests; 53 users-module + 8 step-up tests green; `svelte-check` clean. |
| 2026-09-17 | Root account RC-2 (invisible Root)          | Migration `20260917000002_root_account_invisible.sql` — applied to `dmvault` (`fudnknuvhfdspnlyqlgs`) as `root_account_invisible`. `list_users_impl` drops the Root row (`NOT EXISTS`) so `/users` + search never list it; `get_user_profile_detail_impl` returns NULL for Root unless the caller IS Root, so a direct profile URL 404s for non-root. Verified in DB (`pg_get_functiondef` + security advisor); 134 users-module tests green. |
| 2026-09-17 | Root account RC-1 (System Admin immunity)   | Migration `20260917000001_root_account_foundation.sql` — applied to `dmvault` (`fudnknuvhfdspnlyqlgs`) as `root_account_foundation`. Singleton `private.root_accounts` + RLS self-only is-root oracle + Root-immutability & System-Admin-immunity triggers; `api.is_root()` RPC + `isRootUser` query; `canGovernTarget`/`roleGovernanceDenial` replace `canEditTargetRole`; `changeRole`/`saveUser`/`setUserStatus`/`deleteUser` reject System Admin targets unless Root; UI gating for non-root; 13 new/updated unit tests. |
| 2026-09-17 | Root design revision: System Admin immunity | D9/I10 added — System Admins can no longer demote/archive/delete other System Admins; Root alone governs them (promotion unchanged). RC-1 re-scoped as the FIRST implementation chunk (immunity + `root_accounts` marker foundation); dedicated governance RPCs dropped in favour of the root exception in standard actions. Docs only. |
| 2026-09-17 | Root account design (docs only)            | Grilled design settled → `memory-bank/rootAccount.md`: singular irremovable governance authority above System Admin via `private.root_accounts` marker (not a role); invisible on `/users`; ZK preserved (no god key); MFA no-bypass; append-only audit; one-time inert bootstrap runbook; RC-1…RC-7 implementation plan. |
| 2026-09-07 | Users/[id] injection guard + validation    | `saveUser` scans 5 free-text fields via `firstMarkupField` (audit + 400); `UpdateUserSchema` `.strict()`; UI `maxlength` on name/address; permissions `createRole`/`note` guarded; 11 tests. |
| 2026-09-07 | Account/settings injection guard + hardening | `updateProfile` scans name/contact fields via `firstMarkupField` (audit + 400); `UpdateProfileSchema` phone regex + `.strict()`; `verifyMfa` UUID/6-digit validation; password/hex `.max()` caps; UI `maxlength`; 13 tests. |
| 2026-09-07 | Client/[id] injection guard + validation   | `saveClient` scans 11 free-text fields via `firstMarkupField` (audit + 400); schema `.max()`/email/phone/TIN + `.strict()`; UI `maxlength`; 11 tests. |
| 2026-09-07 | Application/[id] injection guard + hardening | `saveApplication` scans free-text via `firstMarkupField` (audit + 400); schema http(s) URL + per-item `.max(200)`; UI `maxlength`; 7 tests. |
| 2026-09-07 | Timeline input-injection guard            | `rejectInjectedMarkup()` on `saveRemarks` + `addTask`; remarks `.trim()`; UI `maxlength` on remarks/search; 5 tests. |
| 2026-09-07 | Input-injection guard + audit logging      | `$lib/utils/input-injection.ts`; submit action rejects + audits markup (`Input Injection Attempt`, warning); wizard gating in `getStepIssues`. |
| 2026-09-07 | New-filing input hardening                 | 50-file / 20 MiB upload caps, `client_id` / `type_of_invention_id` server verification, length/array alignment. |
| 2026-09-07 | /users/add injection guard                 | `inviteUser` scans free-text fields via `firstMarkupField`, audits + 400s markup; `AddUserFormSchema` trimmed/limited/phone-validated. |
| 2026-09-07 | /invoices/new injection guard              | `createInvoice` + `updateClientTin` scan free-text fields via `firstMarkupField`, audit + 400 markup; 4 tests. |
| 2026-08-11 | Weekly deadline digest cron                | `deadline-checker` → GitHub Actions + `/api/cron/deadline-reminders`. |
| 2026-08-09 | Files body extraction (Client Vault)       | `VaultWorkspaceState` + `/files/[id]`; file categories extended. |
| 2026-08-05 | Archive hub                                | `/archive` with dependency-aware restore + role-gated purge. |
| 2026-08-03 | Invoices detail + enhancements             | `/invoices/[id]` with aging alert, proof lightbox, activity log. |

### Evolution of Decisions

- **2026-07-27**: Confirmed same stack as filechain (SvelteKit, Supabase, Rust/WASM); clean rebuild.
- **2026-07-27**: Scope narrowed — employee-only, no client portal.
- **2026-07-27**: Argon2 pepper → env-based server secret.
- **2026-07-27**: New Supabase project `dmvault`.
- **2026-07-27**: `private` + `api` schema architecture.
- **2026-07-27**: Feature-colocation + `$lib/server/` + size budgets.
- **2026-09-07**: Input injection is rejected and audited (defense-in-depth on top of Svelte auto-escaping).
