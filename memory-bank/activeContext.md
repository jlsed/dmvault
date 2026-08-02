# DMVault — Active Context

## Current Phase

**Feature Rebuild** — Login module, admin layout, dashboard page (backend RPCs & UI), the `/application` list page, the `/application/[id]` detail page, zero-knowledge **Application Files** section, `/client` registry page, `/client/[id]` detail page, `/files` page, `/forms` intake wizard, real-time notifications, the `/users` module (table + view-details sheet + invite form at `/users/add`), the `/setup` set-password page (invite flow), the `/users/[id]/permissions` Edit Access page, and the `/users/[id]` **user profile page** (4-tab layout: Overview / Permissions & Roles / Assigned Client Cases / Activity & Audit Log) are complete. Next: `/application/timeline`, then remaining admin modules (invoices, audit logs UI).


## What Has Been Done

- [x] Analyzed previous codebase (`C:\filechain`) — tech stack, crypto patterns, architecture
- [x] Initialized Memory Bank with project brief, tech context, system patterns, product context
- [x] Identified security improvements needed (hardcoded pepper, iterative RLS fixes)
- [x] Initialized SvelteKit project with locked tech stack
- [x] Set up Rust/WASM crypto module (env-based `DMVAULT_PEPPER`)
- [x] Created `dmvault` Supabase project (`fudnknuvhfdspnlyqlgs`, ap-northeast-2)
- [x] **Login-module DB backend** (2026-07-27): `private` + `api` schemas, 7 tables
      (roles, permissions, role_permissions, user_permissions, user_profiles, user_secret,
      audit_logs), `has_permission()` helper, 21 RLS policies (zero `USING (true)`),
      7 `security_invoker` api views, 3 api functions (`log_failed_login`, `get_my_profile`,
      `admin_create_user_profile`), `handle_new_user` trigger, seed data (9 roles,
      28 permissions, 49 role-permission mappings from novault). Security advisors: **zero warnings**.
- [x] **Login frontend** (2026-07-27): `hooks.server.ts` two-tier auth (fast `getSession`
      guard + lazy verified `safeGetSession`) with AAL2 enforcement; `$lib/server/supabase/server.ts`
      cookie client; `$lib/constants/routes.ts` route classifications; `$lib/server/services/audit.ts`;
      `$lib/features/auth/` (loginSchema + LoginForm w/ superforms+zod4, shadcn Field/Alert/Button);
      `/login`, `/login/setup-2fa` (QR + manual secret), `/login/verify-2fa`; dashboard stub with
      logout. Failed-login Map → `log_failed_login` RPC; audit logs on 2FA events.
      `svelte-check` + lint: **0 errors**.
- [x] **Admin layout** (2026-07-28): layout restructure (LandingNavBar moved to `(landing)/+layout.svelte`,
      landing page moved into group, root layout + `ModeWatcher`); shadcn `sidebar`/`dropdown-menu`/`avatar`
      added; `$lib/constants/navigation.ts` grouped nav config (10 modules); `$lib/components/admin/`
      (`AppSidebar` — icon-collapsible, active-state, zero-knowledge footer badge; `AdminNavBar` — sidebar
      trigger, page title, dark-mode toggle, user dropdown w/ role + logout); `(admin)/+layout.server.ts`
      (session + `api.get_my_profile`); shared `POST /logout` endpoint. check/lint/build: **0 errors**.
- [x] **Test coverage audit** (2026-07-28): Audited existing tests (4 files, 14 passing tests across client/server environments) and identified gaps in Rust WASM crypto, route guard hooks, MFA flow, admin layout, and E2E coverage. Documented details in `testingStatus.md`.
- [x] **Application list page** (2026-07-28): `20260729000001_create_application_module.sql` —
      `client_profiles`, `ip_applications` (status enum, JSONB arrays, team FK → roles), 3 lookup
      tables (novault-exact seeds), 9 RLS policies (team scoping moved from filechain's app-layer
      filter into RLS), 5 `security_invoker` api views, `api.get_my_permissions()` (documented
      lint-0029 exception — caller-scoped, hardened), demo seed (4 clients + 10 applications).
      `(admin)/+layout.server.ts` now returns `permissions`; `/application` added to
      `protectedRoutes`. `$lib/server/queries/applications.ts` — server-side
      filter/search/sort/paginate via URL params, sanitized `.or()` filters, row-by-row zod
      parsing (12 unit tests). `archiveApplication` uses `locals.supabase` only (RLS-enforced,
      no admin client) + audit log. UI: `$lib/features/applications/` (StatusBadge w/ dynamic
      HSL, row w/ ellipsis dropdown + row-click nav, Select-based filter popover, quick-view
      sheet, archive dialog via `<form use:enhance>` + sonner toast),
      `$lib/shared/components/PaginationBar.svelte`, skeleton loading, Vercel-style card
      layout. check/lint/test/build: **0 errors**.
- [x] **Application detail page** (2026-07-28): `/application/[id]` ported from filechain —
      UUID-only routing (no number fallback/307; invalid id or RLS-invisible row → 404, no
      existence leak). `20260730000001_add_get_team_roles.sql` — `api.get_team_roles()`
      SECURITY DEFINER RPC (roles holding `applications.edit`; DB-driven team registry).
      `saveApplication` action: `applications.edit` permission gate, strict zod
      `UpdateApplicationSchema` (mass-assignment guard — old project trusted raw client
      JSON), team validated against `get_team_roles()`, **server-computed audit diff**
      (client never supplies `changes`), RLS-enforced update via `locals.supabase` only,
      `Edited Application` audit entry (notice + changes + IP). Feature layer: shared
      `buildEditData`/`payloadToEditData`/`computeApplicationChanges` (+12 unit tests).
      UI: `ApplicationDetailSections` (shadcn Selects — no raw `<select>`, Calendar
      popovers w/ clear, Textarea, StatusBadge, team Select admin-gated to match RLS
      `WITH CHECK`), `ApplicationActionPanel` (sticky), `ReviewChangesDialog`
      (old → new preview — new UX, not in old project), `<form use:enhance>` with
      one-shot `confirmingSave` gate (Enter-key submits swallowed). Outer layout wrapped
      in `max-w-7xl` centered container (`mx-auto w-full max-w-7xl space-y-6`). shadcn `calendar` +
      `textarea` added. Verification (check/lint/test/build/advisors): **user-run, pending**.

- [x] **Files module — zero-knowledge Application Files** (2026-07-29):
      `20260729000002_create_files_module.sql` — `private.file_metadata` (current-version
      pointer), `private.file_dek` (wrapped per-user DEKs, `UNIQUE(file_id,user_id)`),
      `private.file_ledger` (append-only version hash chain, no UPDATE/DELETE anywhere);
      6 SECURITY DEFINER boolean helpers (break file_metadata↔file_dek policy recursion,
      pinned search_path); 8 RLS policies (files.* perms + uploader/team/admin/DEK-holder
      scope); 3 `security_invoker` api views; atomic SECURITY INVOKER RPCs
      `register_file` + `register_file_revision`; `list_key_directory()` public-key
      directory (documented lint-0029 exception — public keys are shareable by design);
      cascade-archive trigger on `ip_applications.is_archived`; private
      `application-files` storage bucket (signed-URL-only, `{file_id}/{version}` paths,
      zero unauthenticated reads); `files.share` permission seed + team grants.
      Rust: new `vault.rs` — the decrypted X25519 private key lives only in WASM linear
      memory (`Zeroizing`, thread_local): `unlock_vault`/`lock_vault`/`is_vault_unlocked`,
      `decrypt_file_in_vault`, `encrypt_file_in_vault` (revisions reuse the file's DEK),
      `re_encrypt_dek_in_vault`, `hash_file` export; keys NEVER cross into JS.
      Frontend: `$lib/services/supabase/client.ts` (browser client), `$lib/features/files/`
      (types, FilesState rune class w/ vault gate, crypto/{vault,upload,decrypt,share,
      integrity}, 11 components — ApplicationFiles section + FileViewer + 9 dialogs),
      `/application/[id]` integration (files in load, `?/archiveFile` + `?/updateFileMetadata`
      actions w/ audit), `lockVault()` on logout, audit events UPLOAD_FILE/DECRYPT_FILE/
      SHARE_FILE/ARCHIVE_FILE. check/lint/test(47)/build/advisors: **0 errors**.
- [x] **Mandatory key bootstrap** (2026-07-29): admin layout requires a fully populated,
      recovery-confirmed `user_secret`; Rust/WASM getter properties are accessed correctly;
      generation stays browser-memory-only until the user acknowledges saving the one-time
      recovery key, then atomically persists the complete record and completion timestamp.
      The bootstrap's vault password is separate from the login password — it is the backstop
      for legacy/existing users; NEW invited users set one password at `/setup` that is both
      the login and key-derivation password (see the `/setup` entry, 2026-08-02).
      `scripts/build-wasm.mjs` loads `DMVAULT_PEPPER` into the `wasm-pack` child process so
      generated WASM contains the required build-time pepper.
- [x] **Client profiles registry page** (2026-07-29): `/client` route ported and rebuilt.
      `$lib/features/clients/` — `types.ts` (`ClientProfileSchema`, `ClientTypeFilter`,
      `ClientSortColumn`, sort helpers, `getClientDisplayName()`), `ClientTypeBadge.svelte`
      (dynamic theme pills for Company & Individual), `ClientTableRow.svelte`,
      `ClientFilters.svelte` (Client Type filter popover), `ClientSort.svelte` (multi-column
      priority sort), `ClientSheet.svelte` (Quick View drawer), `ArchiveClientDialog.svelte`
      (soft-archiving confirmation dialog via `<form use:enhance>` + sonner toast).
      `$lib/server/queries/clients.ts` — server-side search, filtering, multi-column sorting,
      pagination (PAGE_SIZE = 10), and resilient Zod parsing (`parseClientRows`, unit tests passing).
      `+page.server.ts` — `clients.archive` permission checks via `api.get_my_permissions`,
      soft-archiving (`is_archived = true`, timestamp), and audit log (`Archived Client`).
      `+page.svelte` — dark/light dynamic theme card container, search bar, active filter chips,
      skeleton loading, empty state, and `PaginationBar` with `border-t p-3` wrapper.
      `/client` added to `protectedRoutes`. check/lint/test/build: **0 errors**.
- [x] **Client profile detail page** (2026-07-30): `/client/[id]` ported and rebuilt with DMVault standards —
      strict Zod validation (`UpdateClientSchema` mass-assignment guard), `clients.edit` permission gate,
      server-computed audit diff (`Edited Client`), and RLS-enforced DB writes via `locals.supabase`.
      UI features dark hero header card with 4 summary pills (Email, Phone, Nationality, Tax ID),
      ACTIONS toolbar (with no-op View Files button per constraint and Edit Profile button / Currently Editing badge),
      two-column grid detail cards ("Entity Identity & Profile Details" and "Direct Contact & BIR Tax Details"),
      and floating sticky bottom dock (`ClientEditDock`) for save/cancel controls. Integrated navigation from
      `/client` list rows and quick view sheet. check/lint/build: **0 errors**.
- [x] **Files module — Files page backend & stats RPC** (2026-07-30): `20260730000003_add_storage_metrics.sql` & `20260730000004_add_client_folder_stats.sql` — `api.get_storage_metrics()` and `api.get_client_folder_stats()` SECURITY DEFINER RPCs (aggregating overall storage metrics and per-client `applications_count`, `files_count`, and `storage_used_bytes`; applied to Supabase project `fudnknuvhfdspnlyqlgs`).
      `$lib/features/files/types.ts` — `ClientProfileWithAppsSchema`, `ClientFolderStatsSchema`, and expanded `SortColumn` (`name`, `applications`, `files`, `storage_used`, `created_at`).
      `$lib/server/queries/files.ts` — `fetchClientFolders` (queries `api.client_profiles` and merges `api.get_client_folder_stats()` metrics concurrently) and `fetchStorageMetrics`.
      `src/routes/(admin)/files/+page.server.ts` — `load` and `actions.archiveClient`.
      `ClientFolderList.svelte`, `ClientFolderGrid.svelte`, and `FilesSort.svelte` — displays live per-client applications, files, and formatted storage used bytes (`formatBytes`), with multi-column sorting by Files Count and Storage Used.
      Unit tests: 7 tests in `src/lib/server/queries/files.test.ts` (100% pass). check/lint/test: **0 errors**.
- [x] **Files module — Files page frontend UI** (2026-07-30): `src/routes/(admin)/files/page.svelte.ts` (companion state class with Svelte 5 runes `$state`/`$derived`/`$effect`, managing search, type filter, sorting, view mode toggling with `localStorage` persistence, pagination, and archive modal state). Feature-colocated components in `$lib/features/files/components/`: `StorageOverviewHeader.svelte` (top metric cards with progress bar & badges), `FilesDirectoryToolbar.svelte` (search, filter, sort, and Grid/List toggle), `ClientFolderGrid.svelte` (card layout matching reference Image 1 with entity badges, 3-dots context menu, and inset applications/files counts), `ClientFolderList.svelte` (table layout matching reference Image 2 with storage allocations), `ArchiveFolderDialog.svelte` (soft archiving modal via `<form use:enhance>` + sonner toast), and `+page.svelte` (~110 lines composition). `svelte-check` + Vitest: **0 errors, 47/47 passing tests**.
- [x] **Supabase Security Advisor audit & Lint 0029 cleanup** (2026-07-30): `20260730000005_harden_stats_functions.sql` & `20260730000006_clear_advisor_lint_0029.sql` — Addressed all 5 `authenticated_security_definer_function_executable` (lint 0029) warnings flagged by Supabase Security Advisor (`api.get_my_permissions`, `api.get_team_roles`, `api.list_key_directory`, `api.get_client_folder_stats`, `api.get_storage_metrics`). Added internal `private.has_permission()` authorization guards to `get_client_folder_stats` (`clients.view`, `files.view`, `dashboard.view`) and `get_storage_metrics` (`dashboard.view`, `files.view`). Refactored all 5 functions into two-tier architecture: `private.<fn>_impl()` (`SECURITY DEFINER` in non-REST `private` schema) + `api.<fn>()` (`SECURITY INVOKER` REST wrapper in `api` schema). Security Advisor audit: **0 function warnings remaining** (100% clean, excluding unconfigured external Auth leaked password protection).
- [x] **Database table migration** (2026-08-01): `20260801000001_migrate_remaining_tables.sql` — Migrated all 7 missing tables from legacy `novault` (`application_tasks`, `company_settings`, `invoices`, `invoice_line_items`, `invoice_payments`, `notifications`, `backup_logs`) into `private` schema with `security_invoker` api views and RLS policies (22/22 legacy tables complete).
- [x] **Dashboard RPC functions & rules cleanup** (2026-08-01): `20260801000002_dashboard_rpc_functions.sql` — Applied `api.get_dashboard_application_stats()` and `api.get_dashboard_revenue_stats()` RPCs to Supabase project `fudnknuvhfdspnlyqlgs`. Refactored dashboard frontend to consume live DB stats via Zod schemas, added `DashboardPageState` companion class, keyed all `{#each}` blocks, and eliminated mock data. svelte-check & build: **0 errors**.
- [x] **Real-time notification panel** (2026-08-02): Ported from filechain with realtime delivery + detail modal.
      `20260802000002_notifications_realtime.sql` — `GRANT INSERT/UPDATE/DELETE ON api.notifications`
      (fixes a silent SELECT-only gap — the `/new-filing` fan-out could not insert through the view);
      `private.broadcast_notification()` AFTER INSERT trigger (`SECURITY DEFINER`, pinned `search_path=''`)
      → `realtime.send(full_row, 'new_notification', 'user:<id>:notifications', private)`;
      RLS `notifications_receive_own` on `realtime.messages` (SELECT only, own topic only — clients
      hold NO publish permission, only the trigger broadcasts). Chosen over Postgres Changes per
      Supabase's "recommended for scalability and security" guidance.
      `$lib/features/notifications/` — types.ts (zod row + broadcast envelope schemas), state.svelte.ts
      (`NotificationsState` rune class: initial REST fetch + private channel subscribe, optimistic
      mark-read / mark-all-read, dedup, `onNew` callback), components (`NotificationBell` — badge,
      All/Unread tabs popover, refetch-on-open availability fallback, sonner toast on arrival;
      `NotificationDetailDialog` — click opens modal w/ full message + absolute/relative time +
      "Open related page" button; replaces old direct-navigation). Mounted in `AdminNavBar`.
      shadcn `tabs` added. Title convention (no UUIDs in `message`) documented in
      `$lib/server/services/notifications.ts`. check/lint/test(104)/build/advisors: **0 errors,
      no new warnings** (3 pre-existing search_path warnings from dashboard/audit RPCs unrelated).
- [x] **Forms module — IP intake wizard** (2026-08-01): `/forms` ported from filechain and rebuilt to DMVault standards.
      `20260801000003_add_file_category.sql` — new `private.file_category` enum (9 legacy FILE_CATEGORIES), `category` column on `private.file_metadata` (default `'Other'`), regenerated `api.file_metadata` view (explicit column list required drop+recreate), and `api.register_file` gained `p_category` (old 10-arg overload dropped to avoid PostgREST ambiguity; defaulted so AddFileDialog keeps working).
      **UX enhancements over the old page**: (1) background auto-save drafts — field snapshot in localStorage + staged File blobs in IndexedDB (`$lib/features/forms/drafts.ts`, per-user keys, 800ms debounce), "Draft saved … ago" header pill, and a `ResumeDraftDialog` on return that restores fields **and** heavy files; (2) direct stepper navigation (completed/visited steps clickable, future steps locked) + inline `StepErrorSummary` on Continue when mandatory fields are missing (click-to-focus links), live per-step issue badges, and a Review-step completion checklist with jump links.
      Feature layer `$lib/features/forms/` (types.ts — `IntakeSubmissionSchema` strict zod + `getStepIssues` single source of truth, drafts.ts, 7 components) + 14 unit tests. `FormsPageState` rune class in `page.svelte.ts` drives navigation/validation/drafts/submit. Team picker is role-gated to match the `ip_applications_insert` RLS `WITH CHECK` (non-admins can only assign their own team).
      Submit is two-phase: server action (`forms.submit` gate, strict zod, RLS-enforced client+application inserts via `locals.supabase`, `Submitted Application` audit log, team+admin notification fan-out via new `$lib/server/services/notifications.ts`) → client-side zero-knowledge encrypted uploads (`uploadEncryptedFile` + `fetchKeyDirectory`, recipients = uploader + assigned team + System Admins) → `goto('/application/[id]')`. Draft cleared on success.
      Phone/Nationality inputs ported into `$lib/shared/components/` (Tabler icons, h-9 shadcn tokens, `nationality.json` copied). `/forms` added to `protectedRoutes` + sidebar nav (IconForms). check/lint/test(95)/build: **0 errors**; advisors: no new warnings.
- [x] **Users module — table, details sheet, invite form** (2026-08-02): `/users` ported from filechain and rebuilt to DMVault standards.
      `20260803000001_users_module.sql` — two guarded two-tier RPCs (lint-0029 pattern): `api.list_users()` (profile fields **+ auth.users email + has_secret** where `has_secret = user_secret.recovery_confirmed_at IS NOT NULL`; includes archived users since the `api.user_profiles` view filters `is_active = true`) and `api.list_roles_with_permissions()` (each role + jsonb permission preset, powers the role cards). Guards: `users.view` / `users.create` respectively. Verified: `*_impl` SECURITY DEFINER w/ pinned `search_path=''`, wrappers SECURITY INVOKER; advisors **no new warnings** (3 pre-existing search_path warnings unrelated).
      **Scope (per constraint)**: only the user management table, view-details sheet, and add-user. NOT ported: edit-role dialog, archive, reset password, full profile page, per-user permissions page.
      **UX improvements over the old page**: (1) **Role cards with permission breakdown** — each role radio card shows description + explicit permission badges (first 4 + "+N more") with an expandable full breakdown grouped by category; System Admin gets a "Full system access" warning treatment; prevents accidental over-privileging. (2) **Unsaved-changes guard** — superforms `tainted` tracking marks dirty state; Cancel/back-arrow/`beforeNavigate` (sidebar/in-app nav) open a `DiscardChangesDialog`, `beforeunload` covers refresh/close; guard disarms after successful invite.
      Feature layer `$lib/features/users/` (types.ts — `AdminUserSchema`, `RoleWithPermissionsSchema`, `AddUserFormSchema`, `getUserStatus` → active/invited/archived; components: UserTableRow, UserStatusBadge, UserSheet, UserFilters, UserSort, RoleCardPicker, AddUserForm, DiscardChangesDialog). `$lib/server/queries/users.ts` — `parseUserQuery`, `applyUserQuery` (in-memory filter/sort/paginate, staff table is small), `fetchUsers`, `fetchRolesWithPermissions` + 12 unit tests.
      `/users` follows the `/application` design (header + Card toolbar: search/role+status filters/sort/refresh, active-filter chips, skeleton rows, Empty states, `border-t p-3` PaginationBar). Row click opens the details sheet.
      `/users/add` server action `inviteUser`: `users.create` gate (load 403 + action re-check), superforms+zod, **System-Admin-assignment guard** (only System Admins may grant System Admin, mirrors legacy editRole rule), role-exists check (FK), `createServiceClient().auth.admin.inviteUserByEmail(redirectTo: /auth/callback)`, profile update via service client (handle_new_user trigger creates the row first), `Added Account` audit log. **Deviation documented**: no `user_permissions` preset copying — `has_permission()` falls back to role grants, avoiding filechain's stale-grant bug class.
      `/auth/callback` (landing) ported: hash-fragment `setSession` + PKCE `exchangeCodeForSession`; invites now route to `/setup` (see the `/setup` entry); recovery redirects to `/login` for now (ponytail: `/reset-password` ships with the password milestone).
      `/users` added to `protectedRoutes`. check/lint/test(116, +12 new): **0 errors**. Production build skipped per user request.
- [x] **`/setup` set-password page — invite flow complete** (2026-08-02): Ported from filechain and
      adapted to DMVault. **Key decision (user-confirmed): the invited user's single password is BOTH
      the login password and the key-derivation password** (same as the old system). The
      `GenerateKeyDialog` separate-vault-password bootstrap remains unchanged as the backstop for
      legacy/existing users who never completed setup; users who complete `/setup` have a complete
      recovery-confirmed `user_secret` row, so the dialog never appears for them.
      `(landing)/setup/+page.server.ts` — self-guarded via `safeGetSession` (deliberately in NEITHER
      `protectedRoutes` — MFA enforcement would bounce pre-MFA invitees — NOR `authRoutes` — the invite
      session would bounce to `/dashboard`); already-setup guard via `UserSecretSchema` parse →
      `/dashboard`. `setupAccount` action: strict zod `setupAccountSchema` (password min 7 + confirm
      refine + all 7 key-material fields required — server never accepts partial key payloads),
      `auth.updateUser({password})`, RLS own-row `user_secret` insert WITH `recovery_confirmed_at`
      (acknowledged client-side pre-submit; schema requires non-null), `Logged In` audit entry
      ("completed first-time account setup & logged in", parity with legacy trail), 303 →
      `/login/setup-2fa`. Partial-failure message preserved ("Password was set but master key setup
      failed…").
      `$lib/features/auth/` — `setupAccountSchema` in types.ts + `SetupAccountForm.svelte`: two-stage
      superforms flow — password+confirm → `onSubmit` intercept runs WASM `generateUserSecret()`
      (encrypted payload into hidden `$form` fields) → recovery-key step (copy button + "I saved it"
      checkbox, `GenerateKeyDialog` UX) → `keysReady` flag lets the real post through superforms
      natively. `/auth/callback` now routes by `type`: invite → `/setup`; recovery → `/login`
      (ponytail until `/reset-password` ships). 9 unit tests in `page.server.test.ts`.
      check/lint/test(125): **0 errors**.
- [ ] **NOTE for next milestone**: seed grants `users.create` to NO role (only System Admin bypasses, same as novault). If User Admins should invite staff, add `SELECT private._seed_role_perm('User Admin', 'users.create')` — flagged to user, not applied silently.
- [x] **Users module — Edit Access page** (2026-08-02): `/users/[id]/permissions` ported from filechain
      and rebuilt to DMVault standards, with 4 user-requested UX enhancements.
      `20260804000001_user_access_module.sql` — `api.get_user_access(p_user_id)` two-tier RPC
      (lint-0029 pattern, guarded by `permissions.manage`): target profile + auth email + `has_secret`
      + `override_ids` in one call (email requires auth.users → DEFINER impl); `roles_delete` RLS
      policy with the system-role guard **in the policy** (`is_system = false AND has_permission(…,
      'permissions.manage')`) + `GRANT DELETE ON api.roles` — enables custom-role deletion with FK
      RESTRICT on `user_profiles.role` as the in-use backstop (`role_permissions` cascades).
      **Key semantic (unchanged from users module)**: overrides are **additive-only** —
      `has_permission()` = System Admin bypass → `user_permissions` direct grant → `role_permissions`
      fallback. There is deliberately **no per-user deny** (user decision). So the matrix shows
      inherited grants locked (🔵 Role Default badge) vs explicit overrides (🟣 Override badge).
      **No preset copying / no user_permissions sync on preset save** — role fallback makes preset
      changes instant; filechain's stale-grant sync loop was not ported (documented deviation).
      **4 enhancements**: (1) search + category chip filter bar above the matrix (`AccessMatrixToolbar`,
      shared by user matrix / preset sheet / compare drawer); (2) semantic source badges per row;
      (3) `ReviewAccessChangesDialog` — review-before-commit with exact diff (+ Granted / − Revoked,
      labels not UUIDs) + optional audit note (≤200 chars → audit `changes` jsonb); (4)
      `RoleCompareSheet` — side-by-side role comparison drawer with "differences only" toggle.
      All 4 actions (`saveOverrides`, `saveRolePreset`, `createRole`, `deleteRole`) are zod-validated,
      `permissions.manage`-gated (load 403 + action re-check), RLS-enforced via `locals.supabase`
      (no service client — fixes filechain's admin-client pattern), use **server-side diffs** (never
      wipe-and-reinsert, preserving `granted_at`/`granted_by` on untouched rows), and audit-log
      (`Edited Account`, notice/warning) with key lists + counts + note in `changes`.
      Feature layer: shared `AccessMatrix.svelte` (tri-state category bulk toggles, locked inherited
      rows), `AccessMatrixToolbar`, `RolePresetList` (sidebar + Compare/New Role), `RolePresetSheet`,
      `RoleCompareSheet`, `ReviewAccessChangesDialog`, `CreateRoleDialog`, `DeleteRoleDialog` +
      `UserAccessPageState` companion rune class (editable sets, filters, drawer/dialog state,
      unsaved-changes guard). "Edit Access" item (key icon) added to `UserTableRow` dropdown, gated
      on `permissions.manage`. Unsaved-changes guard reuses `DiscardChangesDialog` (beforeNavigate +
      beforeunload). 14 unit tests in `features/users/access.test.ts`.
      check/lint/test(148)/build/advisors: **0 errors, no new warnings** (3 pre-existing search_path
      warnings from dashboard/audit RPCs unrelated).
- [x] **Users module — `/users/[id]` profile page with 4-tab layout** (2026-08-02): Ported from
      filechain's flat profile page and rebuilt as a tabbed detail surface with 4 user-approved UX
      enhancements. `20260804000002_user_profile_detail.sql` — `api.get_user_profile_detail(p_user_id)`
      two-tier RPC (lint-0029 pattern, guarded by `users.view` — NULL on missing target AND on
      insufficient privilege, no existence leak): full profile + auth email + `has_secret` +
      **`effective_permissions`** (each catalog grant with `source: 'system'|'role'|'override'`,
      computed via `private.has_permission` so the catalog views stay `permissions.manage`-locked).
      **Architecture**: shared `[id]/+layout.server.ts` (target + viewer role + capability flags) and
      `+layout.svelte` (back button, `UserProfileHeader` hero card with 4 pills, `UserProfileTabs`
      route-link tab bar — deep-linkable, `aria-current`, Permissions tab hidden without
      `permissions.manage`) wrapping 4 tabs.
      **Tab 1 Overview** (`/client/[id]` design language): ACTIONS toolbar (Edit Profile / Currently
      Editing badge, Archive↔Restore button), two-column edit-in-place detail cards
      (`UserDetailSections` — shadcn Selects, shared `PhoneInput`, no raw `<select>`), floating
      `UserEditDock`, `EffectivePermissionsCard` (collapsible: 12-item capability spotlight with
      ✓/✗ + source badges, grouped full matrix, "Manage in Permissions & Roles" link, System-Admin
      full-access notice), `UserSecuritySummaryCard` (last login w/ IP, key-event count, vault
      status, 5 latest operations, doc-ops counter; locked state without `audit_logs.view`).
      **`saveUser` action**: `users.edit` gate, strict zod `UpdateUserSchema` (mass-assignment
      guard), **server-computed audit diff** (filechain trusted the client's diff — fixed),
      RLS write via `locals.supabase` only (filechain's role-change admin-client `user_permissions`
      wipe-and-sync deliberately NOT ported — role fallback makes it instant). **Role rules (user
      decision)**: only System Admins may change ANY user's role; a System Admin can never change
      their OWN role (self-demotion lockout guard) — enforced server-side via `canEditTargetRole`
      and mirrored in the UI (locked role field with explanation). **Dirty-state guard**:
      `beforeNavigate` → `DiscardChangesDialog`, `beforeunload` for refresh/close; **inline
      validation on blur** (required names; phone per-country digit count via phone_format.json
      metadata — `isValidUserPhone`), Save disabled while invalid/unchanged. **Archive/restore**:
      `setUserStatus` action (`users.archive` gate, **self-archive blocked**, `Archived Account` /
      `Restored Account` audit entries — the legacy system archived silently).
      **Tab 2 Permissions & Roles**: existing Edit Access page nested under the layout (redundant
      header removed; matrix/preset/compare/review machinery untouched).
      **Tab 3 Assigned Client Cases**: team-scoped (`team_assigned = target.role`, RLS-scoped to
      the viewer, `applications.view` gate with locked state; explanatory empty state for
      administrative roles via `isCaseBearingRole`) — table with client name, StatusBadge,
      deadline, deep-link to `/application/[id]`.
      **Tab 4 Activity & Audit Log**: the target's own audit trail (actor_id = target, newest
      first, 100-row window) from the RLS-gated `api.audit_logs` view — event-type icon, severity
      badges, IP, absolute + relative timestamps; locked state without `audit_logs.view`.
      Feature layer: `types.ts` (+`UserProfileDetailSchema`, `EffectivePermissionSchema`,
      `UpdateUserSchema`, `UserActivityEntrySchema`, `UserCaseSchema`, `CAPABILITY_SPOTLIGHT`),
      pure helpers `profile.ts` (phone parse/combine/validate, edit-data snapshot/payload/diff/
      dirty, `canEditTargetRole`, `groupUserActivity`, `isCaseBearingRole`, `formatRelativeTime`),
      7 new components, `fetchUserProfileDetail`/`fetchUserActivity`/`fetchUserTeamCases` in
      `$lib/server/queries/users.ts`. Entry points: UserTableRow dropdown gained "Open Profile",
      UserSheet footer gained "Open Full Profile" button. 31 unit tests in
      `features/users/profile.test.ts`. check/lint/test(184)/build/advisors: **0 errors, no new
      warnings** (3 pre-existing search_path warnings unrelated).


## Immediate Next Steps

1. **MANUAL (user)**: Add `api` to Supabase Dashboard → Settings → Data API → Exposed schemas
2. **MANUAL (user)**: Create first user in Dashboard → Auth, then set `role = 'System Admin'`
   in `private.user_profiles` (profile row auto-created by `handle_new_user` trigger)
3. **Forgot/reset password pages** (login form links to `/forgot-password` — route-less; `/auth/callback` recovery links land on `/login` — add `/forgot-password` + `/reset-password` and re-point the callback's `type=recovery` branch)
4. **Set up CI/CD** (GitHub Actions → Vercel)
5. **Port agent rules/skills** from `.agents/` and `.github/instructions/`
6. **Optional**: grant `users.create` to User Admin role if non-System-Admins should invite (see note in Users module entry)


## Active Decisions

- **Tech stack**: Locked — SvelteKit 2 + Svelte 5 + Supabase + Rust/WASM (no changes)
- **Encryption**: Same algorithms (AES-256-GCM, X25519, Argon2id) but improved key management
- **WASM Key Encapsulation**: Decrypted X25519 private keys and DEKs must remain strictly inside WASM memory (`zeroize` on drop). JS never handles raw unencrypted keys (fixes `filechain`'s key exposure bug).
- **Database**: New Supabase project (not reusing novault instance)
- **UI**: shadcn-svelte with Tailwind CSS 4
- **Scope**: Employee-only platform — no client-facing portal. All file operations performed
  by staff on behalf of clients.

## Resolved Decisions

- **Argon2 pepper**: Kept as an additional server-side secret (env-based, not hardcoded in source).
  Combined with per-user random salts for key derivation.
- **Supabase project**: New project named `dmvault` — not reusing novault.
- **Schema architecture**: `private` + `api` two-schema design. ALL tables in `private` (NOT
  exposed to Data API), views/functions only in `api` with `SECURITY INVOKER`. This fixes
  filechain's critical flaws: 22 SECURITY DEFINER views bypassing RLS, `auth.users` exposed
  to `anon`, 10 SECURITY DEFINER functions callable anonymously, and 20+ `USING (true)` RLS
  policies. `public` schema left empty with default privileges revoked.
- **Frontend architecture**: Feature-colocation over type-scatter. `$lib/server/` for
  server-only code (build-enforced, fixes filechain's unguarded service-role client),
  `$lib/features/<domain>/` holding components + state.svelte.ts + types.ts (+ crypto/ for
  files), `$lib/shared/` for cross-domain UI only. Size budgets: pages ≤150 lines,
  components ≤300 lines, companion `page.svelte.ts` mandatory for stateful pages. Fixes
  filechain's 33KB god pages, `patenting-client/` naming chaos, 7 overlapping
  `utils/file-*.ts`, and 345-line DatabaseTypes.ts god file.
- **Scope**: Employee-only platform — no client-facing portal. All file operations performed
  by staff on behalf of clients.
- **Timeline**: 1 month total. MVP = 90% feature replacement of the old system (filechain/novault).
  The previous system remains live until DMVault is ready for full cutover.
- **Goal**: 100% replacement of the old system. DMVault is not an incremental upgrade — it's a
  clean rebuild designed to fully supplant filechain/novault in production.
