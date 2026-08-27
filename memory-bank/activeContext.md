# DMVault — Active Context

## Current Phase

**Feature Rebuild** — Login module, admin layout, dashboard page (backend RPCs & UI), the `/application` list page, the `/application/[id]` detail page, zero-knowledge **Application Files** section, `/client` registry page, `/client/[id]` detail page, `/files` page, `/forms` intake wizard, real-time notifications, the `/users` module (table + view-details sheet + invite form at `/users/add`), the `/setup` set-password page (invite flow), the `/users/[id]/permissions` Edit Access page, the `/users/[id]` **user profile page** (4-tab layout), the `/invoices` **list page** (AR aging breakdown + rich filter bar), `/invoices/new` (invoice creation wizard), `/invoices/[id]` (invoice detail page + aging alert, proof lightbox, activity log), `/settings` (**Company Details** — BIR credentials with TIN masking, ATP validity tracking, live invoice preview, and change history), `/reports` (**Reports hub** — 3 report types with aggregate RPCs, preset chips + optimistic live preview, PDF export), `/archive` (**Archive hub** — unified retention page with fuzzy search/chips/sort, expiring-alert card, dependency-aware batch restore, role-gated permanent delete, daily purge cron), `/system/health` (**System Health** — live infra metrics with auto-poll, 24h/7d trend sparklines, platform uptime + incidents, 100 GB storage thresholds, Vercel Analytics + Speed Insights), `/account/settings` (**Account Settings** — personal profile edit, password change with WASM key re-wrap, 2FA device swap, recovery-key regeneration, Active Sessions & Device Management with GeoIP + Revoke-All-Others, personal security audit log), and `/application/timeline` (**Application Timeline** — filter/search/sort toolbar with status pills + team filter, List ⇄ Calendar deadline view toggle, task assignees + due dates with automated notifications, last-modified micro-history), and `/settings/backups` (**Backup & Recovery Center** — DB-gated automated schedule (daily/weekly/monthly/paused), manual snapshots, point-in-time disaster recovery, live-polling history), and the **password recovery flow** (`/forgot-password` + `/reset-password` + `/auth/confirm`), and `/files/[id]` (**Client Vault** — per-client application sections with encrypted files, document toolbar, drag-and-drop uploads, batch actions, version lineage graph) are complete. Next: remaining admin modules (audit logs UI exists at `/audit-logs` — verify scope), then CI/CD.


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
- [x] **Email-code second factor** (2026-08-20): "Other way to verify" on `/login/verify-2fa` —
      alternative 6-digit email code to the mandatory TOTP authenticator. New `sendCode`/`verifyCode`
      actions, `sendLoginCodeEmail` (Resend), `$lib/server/services/step-up.ts` HMAC step-up cookie
      (`dmvault_email_mfa`), `hooks.server.ts` accepts it alongside AAL2, logout clears it.
      10 unit tests; check/lint/test(713) 0 errors; advisors: no new warnings.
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
- [x] **Invoices module — `/invoices/new` creation wizard + 42501 grant fix** (2026-08-03):
      `20260803000004_invoice_base_grants_and_numbering.sql` — **root cause of the /invoices
      42501 errors**: 20260801000001 granted SELECT on the api.* views but never on the
      underlying private.* base tables (security_invoker views require BOTH — same bug class
      as the notifications fix). Granted base-table + view DML privileges for ALL six tables
      from that migration (invoices, invoice_line_items, invoice_payments, application_tasks,
      company_settings, backup_logs). Also ported from novault (never migrated):
      `invoice_number_seq`/`receipt_number_seq` + `trg_generate_invoice_number`
      (`INV-YYYY-000001`) / `trg_generate_receipt_number` (`RCT-YYYY-000001`) triggers and
      `private.update_invoice_on_payment()` (SECURITY DEFINER, pinned `search_path=''` — keeps
      amount_paid/ewt/status in sync without RLS silently filtering its aggregate).
      MCP-verified: grants audit, `SET ROLE authenticated` smoke test (no more 42501),
      rolled-back insert returns `INV-2026-000001`, advisors: no new warnings.
      **The 4 requested UX enhancements**: (1) **inline TIN modal** — the missing-TIN warning
      gained an "Add TIN now" button opening `ClientTinDialog` (`?/updateClientTin` action,
      `clients.edit`-gated, `UpdateClientTinSchema`, server-computed `Edited Client` audit
      diff; local state updated in place — zero navigation/draft loss); (2) **searchable
      comboboxes** — new shared `$lib/shared/components/EntityCombobox.svelte` (fuzzy search
      via `$lib/utils/fuzzy.ts` token+subsequence scorer, full ↑/↓/Enter/Esc keyboard nav,
      snippet-driven rich rows) powering `ClientCombobox` (name/TIN/email, inline TIN badges)
      and `ApplicationCombobox` (title/app #, client-scoped); (3) **line-item drag-and-drop** —
      `LineItemsTable.svelte` (shadcn Table per the application-page pattern): grip-handle
      HTML5 DnD with drop indicator + keyboard-accessible hover/focus chevron move buttons +
      per-row Duplicate button; (4) **localStorage draft auto-save** — `drafts.ts` (per-user
      key, zod-validated snapshot, 800ms debounce, `draftReady` gate so the resume prompt
      never gets overwritten), "Draft saved … ago" header pill, `InvoiceDraftDialog`
      resume/discard prompt, cleared on successful create.
      `create.ts` holds `CreateInvoiceSchema` (strict zod, mass-assignment guard),
      `computeVatBreakdown` (VAT-inclusive semantics ported verbatim), picker-row schemas, and
      pure `createLineItem`/`duplicateLineItem`/`moveLineItem` helpers. Server action
      `createInvoice`: session + `invoices.create` re-check, application↔client ownership
      verification, server-side VAT compute, RLS-enforced inserts via `locals.supabase` only,
      `Created Invoice` audit entry (notice). Post-create redirects to `/invoices` with toast
      (`/invoices/[id]` not built yet). `/invoices` list header gained a permission-gated
      "New Invoice" button. `NewInvoicePageState` companion class in `page.svelte.ts`
      (⚠️ instance must be named `form`, NOT `state` — a `state` variable collides with the
      `$state` rune in the same file). 43 new unit tests (VAT breakdown, fuzzy matcher,
      schemas, line-item helpers, drafts). check/lint/test(249)/build/advisors: **0 errors**.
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
- [x] **Invoices module — `/invoices/[id]` detail page + 3 requested enhancements** (2026-08-03):
      Ported from filechain and rebuilt to DMVault standards. `20260804000003_payment_proofs_bucket.sql`
      — private `payment-proofs` storage bucket (signed-URL-only, storage RLS gated by
      `invoices.view` SELECT / `invoices.edit` INSERT via `private.has_permission`, no
      UPDATE/DELETE — immutable proofs, `{invoice_id}/{uuid}.{ext}` paths). **User decision:
      proofs are NOT zero-knowledge encrypted** — operational receipts any authorized finance
      staff must view/download instantly without a vault unlock.
      **Load**: UUID-only routing (invalid id or RLS-invisible row → 404); `fetchInvoiceDetail`
      (invoice + billing embed incl. TIN/address/business style, line items by sort_order,
      payments w/ `user_profiles` embed, company settings singleton); `fetchInvoiceActivity`
      only when viewer holds `audit_logs.view` (locked state otherwise — RLS would silently
      return zero rows). **Actions** (all `invoices.edit`-gated + server re-read status
      guards): `sendInvoice` (Draft→`Issued`, `Edited Invoice`/"Sent Invoice" audit, notice),
      `cancelInvoice` (blocks Paid/Cancelled, proper `CancelInvoiceDialog` replaces legacy
      `window.confirm`, warning audit), `recordPayment` (strict `RecordPaymentSchema`,
      server-recomputed EWT, balance guard, proof path validated regex+invoice-prefix,
      `Recorded Payment` audit w/ receipt number). Payment sync trigger (20260803000004)
      auto-updates amount_paid/ewt/status.
      **The 3 requested enhancements**: (1) **Aging Alert Indicator** — `AgingAlertBadge`
      ("14 Days Overdue") next to the status badge; `getAgingAlertDays()` = receivable &&
      past due, computed from `due_date` (never the stored `Overdue` flag — also catches the
      Issued-past-due drift case); (2) **`ProofLightbox`** — full-screen interactive proof
      viewer replacing the basic modal: zoom (buttons + wheel, 25–500%), drag-to-pan, 90°
      rotation, reset, direct download (blob → `proof-{receipt}.{ext}`), keyboard shortcuts
      (Esc/+/-/0/R), signed URL via browser client (300s); (3) **`InvoiceActivityCard`** —
      collapsible audit timeline matched by invoice number in `details` + the 4 invoice
      event types (no schema change, retroactive): event icons, severity badges, absolute +
      relative timestamps, IP addresses; locked state without `audit_logs.view`.
      Feature layer: `types.ts` (+line item/payment/company/activity schemas, aging helper),
      `payments.ts` (PAYMENT_METHODS/EWT_RATES ported, `RecordPaymentSchema`, EWT math,
      proof-path helpers), 9 components (preview, summary, history, payment dialog w/ shadcn
      Selects — no raw `<select>` like legacy, lightbox, activity, cancel dialog, aging badge),
      `InvoiceDetailPageState` companion class. Wiring: InvoiceSheet "Open Full Invoice"
      footer button; `/invoices/new` post-create redirect now lands on `/invoices/[id]`.
      20 unit tests in `payments.test.ts`. check/lint/test(271): **0 errors**; advisors:
      no new warnings (3 pre-existing search_path + 1 auth leaked-password, unrelated).
      Production build skipped per user request.
- [x] **Settings module — `/settings` Company Details page + 3 requested enhancements** (2026-08-03):
      Ported from filechain's `settings/company` and rebuilt to DMVault standards; nav renamed
      "Settings" → **"Company Details"** (navigation.ts IconBuilding + AdminNavBar dropdown),
      `/settings` added to `protectedRoutes`. `20260804000004_company_settings_history.sql` —
      `private.company_settings_history` (append-only, 9-field snapshots + `changed_by` →
      user_profiles + `valid_from`/`valid_to` effective windows), AFTER UPDATE trigger
      `private.log_company_settings_change()` (SECURITY DEFINER, pinned `search_path=''`,
      `changed_by = auth.uid()` — sole writer, same pattern as file_ledger), RLS SELECT gated
      by `settings.view` (no write policies), `api.company_settings_history` security_invoker
      view + base-table grant (20260803000004 bug class avoided). MCP-verified: rolled-back
      update snapshots OLD values; a committed row with a real session UUID confirms
      `auth.uid()` capture end-to-end; advisors: no new warnings.
      **The 3 requested enhancements**: (1) **TIN auto-masking** — shared `TinInput.svelte` +
      `$lib/utils/tin.ts` (`formatTin` groups 3-3-3-3 as you type, digit-strip, 12-digit cap,
      `isValidTin` 9/12-digit check); used for company + printer TIN and retrofitted into
      `ClientTinDialog`; (2) **ATP validity indicator** — `getAtpValidity()` (BIR 5-year
      window, 180-day warning) + `AtpValidityBadge` (emerald valid-until / amber expires-in-N-days /
      red expired) next to the ATP Date Issued field and in the preview footer; (3) **live
      invoice preview** — `InvoicePreviewPane` mirrors `InvoicePreviewCard`'s BIR header/footer,
      updating in real time (sticky right rail on xl, stacks below on mobile) with a
      Saved/Unsaved indicator. **Bonus: Audit & Change History tab** — `buildSettingsTimeline()`
      chains trigger snapshots into revision events (successor diffing: newest snapshot → live
      row), `SettingsHistoryTimeline` shows the current registration (in-effect-since + setter)
      and per-event changer, absolute+relative timestamps, effective ranges, and red/green
      old → new field chips.
      **Page design** (client/[id] edit-in-place pattern): read-only cards → "Edit Details"
      (settings.company-gated — System Admin only, matching legacy) → floating `SettingsEditDock`
      + dirty-state guard (`beforeNavigate` → `SettingsDiscardDialog`, `beforeunload`) + inline
      TIN validation; shadcn Tabs (Company Details / Audit & Change History), shadcn Select for
      VAT status + shared `DatePicker.svelte` (ported from applications' EditDatePicker, gained
      `onValueChange`) replacing legacy raw `<select>`/`<input type="date">`. `updateSettings`
      action: session + `settings.company` re-check, strict `UpdateCompanySettingsSchema`
      (mass-assignment guard, TIN/date regex), **server-computed audit diff** (no-op short-circuit),
      RLS write via `locals.supabase` only, `Edited Company Settings` audit (notice + changes + IP).
      Feature layer `$lib/features/settings/` (types.ts — canonical `CompanySettingsSchema`,
      re-exported by invoices/types.ts; helpers.ts — ATP validity, labeled diffs, timeline;
      7 components), `$lib/server/queries/settings.ts` (zod-parsed fetches, history embeds
      changer profile via `user_profiles!left`), `SettingsPageState` companion class.
      30 unit tests (tin utils, ATP windows, diffs, timeline). check/lint/test(301): **0 errors**.
- [x] **Reports module — `/reports` hub + preset chips & optimistic live preview** (2026-08-04):
      Ported from filechain and rebuilt to DMVault standards. `20260804000005_reports_module.sql`
      — three two-tier aggregate RPCs (dashboard/lint-0029 pattern): `api.get_report_filings(p_from,
      p_to)` (Monthly Filing: by-type filings, current+prev revenue, 6-month trend, company header),
      `api.get_report_client_stats()` (client type totals, nationality ranking, top-10 clients by
      filings, filing split — all-time), `api.get_report_audit(p_from, p_to)` (severity counts,
      event breakdown, top users, top-10 security alerts, 6-month trend). **Key design decision
      (user-confirmed)**: RLS gap — a Finance Officer holds `reports.view` but can't read
      ip_applications/client_profiles/audit_logs directly, so RPCs return AGGREGATES ONLY across
      the boundary (base-table RLS untouched). Guards: `reports.view` (all) + `audit_logs.view`
      (integrity — defense in depth; Finance Officer sees a `ReportLockedCard`). `SET search_path=''`
      on impls AND wrappers (`20260804000006` — cleared all 3 lint-0011 warnings; advisors: no new
      warnings). MCP-verified: unauthenticated → access denied; System Admin JWT → valid payloads.
      **Prev-window fix**: calendar-month ranges compare to the previous calendar month; other
      ranges to the equal-length preceding window (legacy anchored prev to the selected month even
      in custom mode — inconsistent). **The 2 requested enhancements**: (1) **preset chips** —
      This Month / Last Month / This Quarter / YTD / Last 30 / Last 90 + Specific Month (shadcn
      Select, no raw `<select>`) + Custom (shared `DateRangePicker`); (2) **optimistic live
      preview** — no Generate button; report auto-loads and re-fetches on any config change via
      same-route `goto(keepFocus, noScroll)` with URL params as source of truth (deep-linkable);
      previous payload stays rendered dimmed + "Updating report…" pill while `navigating` is
      in-flight (no full page state transition). **Design**: charts hand-rolled (SVG donut, CSS
      bar rows, SVG line chart) matching the dashboard's no-chart-lib language; 3 document-style
      previews (doc header/footer + key highlights) mirroring the PDF. **PDF export**: ported
      `PdfReportBuilder` + 3 narrative builders to `$lib/features/reports/pdf/` (jsPDF, logo
      base64 asset ported); gated by `reports.generate`; `?/logExport` action writes a
      `Generated Report` audit entry (legacy exported silently). Feature layer:
      `$lib/features/reports/` (types.ts — zod payload schemas + formatters; presets.ts — UTC
      date math; analysis.ts — shared highlight/breakdown computations for preview AND PDF;
      pdf/; 12 components), `$lib/server/queries/reports.ts` (parseReportQuery + 3 RPC fetches),
      `ReportsPageState` companion. `/reports` added to `protectedRoutes`. 40 unit tests
      (presets, analysis, query parsing). check/lint/test(339): **0 errors**; advisors: no new
      warnings.
- [x] **Archive module — `/archive` hub + 5 requested enhancements** (2026-08-05): Ported from
      filechain's `settings/archived` and rebuilt to DMVault standards. **User decision: unified
      top-level `/archive` hub** (System nav group, IconArchive) over per-entity tabs or the old
      settings sub-page; entity pages gained permission-gated "View Archived" deep links
      (`/archive?type=clients|applications|files`).
      `20260805000001_archive_module.sql` — 3 `security_invoker` archived views
      (`api.archived_client_profiles` / `archived_ip_applications` / `archived_file_metadata`)
      with `SELECT, DELETE` granted to **service_role only** (hard-delete surface — PostgREST
      can't reach `private` tables, authenticated gets no DELETE anywhere); two two-tier RPCs
      (lint-0029 pattern): `api.list_archived_items()` (permission-filtered by
      clients/applications/files.archive; returns **relational context** — file → application
      title + client name, app → client name + linked archived file ids, client → linked
      archived application ids — fixing the "which application is this file from?" gap) and
      `api.restore_archived_items(p_items jsonb)` (single-transaction batch restore,
      topological clients→apps→files, per-item outcomes: restored / not_found / no_permission /
      parent_archived; idempotent with the app→files cascade trigger); `archive.purge`
      permission seeded to System Admin only (user decision over a hard role check).
      **The 5 requested enhancements**: (1) **toolbar** — live fuzzy search across all sections
      (existing `fuzzyFilter` over name/context/parent/children), category chips with counts
      (All / Expiring < 7 Days / Clients / Applications / Files), multi-column priority sort
      (Days Remaining / Archive Date / Name / Type); (2) **`ExpiringAlertCard`** —
      high-visibility amber card spotlighting ≤7-day items with per-type breakdown + top-4
      urgent preview + Review shortcut (chip + sort); (3) **Delete Permanently** —
      `archive.purge`-gated, single-item only (user decision), typed `DELETE` confirmation,
      cascade-scope disclosure, `danger`-severity `Permanently Deleted …` audit entry; (4)
      **multi-select checkboxes + floating `BatchRestoreBar`** ("Restore Selected (N)") →
      `BatchRestoreDialog` (auto-includes archived parents recursively, disclosed) →
      `RestoreResultDialog` (per-item restored/skipped-with-reason); (5) **dependency-aware
      `RestoreItemDialog`** — archived parent shown ("will be restored too") + pre-checked
      1-click cascade ("Also restore N linked archived files").
      **Cron**: `/api/cron/purge-archived` (`CRON_SECRET` Bearer, daily `0 0 * * *` via new
      `vercel.json`) → shared `$lib/server/services/archive-purge.ts` — RESTRICT-safe order
      files→apps→clients, skips parents with remaining children, removes `application-files`
      blobs (`{file_id}/{version}`), `Purged Archived Items` system audit (null actor_id), and
      deduped-per-day in-app digests to System Admins (7-day warning → `/archive?type=expiring`
      + post-purge summary). `NotificationInput.actorId` widened to `string | null` for system
      actors. Feature layer `$lib/features/archive/` (types.ts — zod payload schemas,
      `ArchivedItem` union, retention constants; helpers.ts — flatten/retention-math/sort/
      restore+purge scope; 9 components), `$lib/server/queries/archive.ts`,
      `ArchivePageState` companion (client-side filter/sort/paginate over the single payload;
      `syncItems` re-sync on invalidation). 27 unit tests in `helpers.test.ts`.
      check/lint/test(368)/build/advisors: **0 errors, no new warnings**. MCP-verified:
      seed landed (System Admin only), unauthenticated RPC call → access denied.
- [x] **System Health module — `/system/health` rebuild + 4 gap fixes + Vercel Analytics** (2026-08-05):
      Ported from filechain's `system-health` and rebuilt to DMVault standards; **rerouted
      `/system-health` → `/system/health`** (navigation.ts + protectedRoutes `/system`),
      **removed the manual API Latency Test card** (per request — its semantic lives on as the
      automated API Ping trend + live ping overlay). Page gated by new **`system.health`**
      permission (seeded to System Admin only; load 403s otherwise).
      `20260805000002_system_health_module.sql` — `private.health_samples` (15-min cron
      snapshots: query_latency_ms / active_connections / api_ping_ms / storage_ok; RLS SELECT
      by system.health; 8-day rolling retention inside the writer); two-tier RPCs
      `api.get_system_metrics()` (novault port + storage_size_bytes/total_files_count merged
      in — old page called two RPCs) and `api.get_health_trends()` (24h + 7d windows), both
      guarded by system.health OR service_role; trivial `api.health_ping()` probe;
      `api.record_health_sample()` single-tier SECURITY DEFINER service_role-only (same
      pattern as `api.log_failed_login`). MCP-verified: permission-less call → access denied,
      service_role round-trip + sample write → trends reflect the row; advisors: no new warnings.
      **The 4 requested gap fixes**: (1) **auto-poll** — `SystemHealthPageState` 1s ticker
      revalidates `depends('app:system-health')` at 15s/30s/60s (shadcn Select), live pulse
      dot toggle (Live/Paused pill) + countdown progress bar on the header border, mono
      "Updated" timestamp; each poll also measures browser → `/api/ping` RTT (new public
      liveness endpoint) as a live trend overlay; (2) **trend sparklines** — 24h/7d toggle over
      hand-rolled SVG sparklines for Query Latency, Active DB Connections, API Ping RTT
      (bucketed averages, gap-breaking nulls, min/avg/max footer) fed by cron samples + the
      live overlay (`buildTrendSeries`); (3) **uptime + incidents** — sample-based uptime
      badges (7d shown; null until samples accumulate) and an expandable **Recent Platform
      Incidents** log per platform (Atlassian Statuspage `incidents.json`, newest 5, status/
      impact/resolved badges) alongside the ported core-component status lists; (4) **storage
      thresholds** — limit raised to **100 GB** (file-storage only; DB size is its own stat,
      no % meter per user decision) with amber@80%/red@95% tick marks on the meter, alert
      banners, and deduped-per-day cron notifications to System Admins via
      `/api/cron/health-sample` (CRON_SECRET, `*/15 * * * *` in vercel.json).
      **Vercel Analytics + Speed Insights**: `injectAnalytics()` (was already a dependency but
      never wired) + `injectSpeedInsights()` (new `@vercel/speed-insights` package) in the root
      layout; **Site Analytics section** on the page — visitors/pageviews totals, daily
      visitors sparkline, Speed Insights web-vitals p75 cards (LCP/INP/CLS/FCP/TTFB with
      web.dev rating colors + good/NI/poor distribution bars), and bar-row breakdowns for Top
      Pages, Referrers, Countries, Devices, Operating Systems — all via the Vercel REST API
      (`/v1/query/web-analytics/visits/*`, `/v1/query/speed-insights`) in
      `$lib/server/services/vercel-analytics.ts` with defensive normalizers; guided
      **Connect Vercel** setup card when VERCEL_TOKEN/VERCEL_PROJECT_ID(/VERCEL_TEAM_ID) are
      absent, in-card error state on API failure. Feature layer `$lib/features/system/`
      (types.ts — zod RPC/statuspage/payload schemas; helpers.ts — thresholds, latency
      grading, bucketize/sparkline geometry, trend assembly, uptime, statuspage + vitals
      mappings; status-styles.ts — central level palettes; 7 components),
      `$lib/server/queries/system-health.ts`, `$lib/server/services/statuspage.ts`.
      21 unit tests in `helpers.test.ts`. check/lint/test(389)/build: **0 errors**.
- [x] **Account Settings module — `/account/settings` + Active Sessions & personal audit log** (2026-08-06):
      Ported filechain's root `settings/` account page (ChangePasswordForm / ManageMfaCard /
      GenerateRecoveryKeyCard) and rebuilt to DMVault standards with the requested additions.
      Route lives in `(admin)/account/settings/` — deliberately OUT of the sidebar (user
      decision); reachable from the AdminNavBar user dropdown ("Account Settings" above
      "Company Details"); `navigation.ts` gained a `routeTitles` fallback map so
      `getNavTitle` resolves non-sidebar routes; `/account` added to `protectedRoutes`.
      `20260806000001_account_settings.sql` — two-tier `api.list_my_sessions()` RPC
      (caller-scoped DEFINER impl reads `auth.sessions` — user_agent/ip/aal/activity
      timestamps, expired rows dropped; documented lint-0029 exception class like
      `get_my_permissions`; both tiers `search_path=''`) + **`audit_logs_select_own`
      policy** (`actor_id = auth.uid()` SELECT — every user can now read their OWN audit
      trail through the existing security_invoker `api.audit_logs` view; user decision
      over a dedicated RPC). MCP-verified: prosecdef/search_path inspection, `SET ROLE
      authenticated` smoke test, advisors: **no new warnings**.
      **Page design**: two shadcn Tabs (user decision) — **Security**: `ProfileCard`
      (edit-in-place name + shared PhoneInput contact number, email/role read-only),
      `ChangePasswordCard`, `MfaCard`, `RecoveryKeyCard`; **Sessions & Activity**:
      `ActiveSessionsCard`, `SecurityActivityCard`. **6 actions**: `updateProfile`
      (strict `UpdateProfileSchema` allowlist — role/is_active can never self-escalate;
      server-computed `Edited Account` diff via `computeProfileChanges`; RLS own-row
      update — `user_profiles_update` already allowed it), `changePassword`
      (superforms + WASM `re_encrypt_private_key` onSubmit intercept proves the current
      password client-side; server re-verifies via `signInWithPassword`, updates auth
      password + re-wrapped `user_secret`, then **`signOut({scope:'others'})` — modern
      flow, current device stays signed in** (user decision over legacy forced logout);
      `Changed Password` warning audit), `enrollMfa`/`verifyMfa` (stale-factor cleanup,
      QR via `qrcode` pkg, InputOTP, unenroll superseded factors, `Changed 2FA Device`),
      `regenerateRecoveryKey` (WASM `generate_recovery_key_for_existing`, one-time key
      display w/ copy + saved-checkbox, `Regenerated Recovery Key` — legacy never
      audited this), `revokeOtherSessions` (Dialog-confirmed, `Revoked Other Sessions`).
      **Sessions & Device Management** (the requested addition): `enrichSessions()`
      flags the current session via the access-token `session_id` JWT claim
      (`getSessionIdFromJwt`) and resolves approximate locations server-side via
      **ipwho.is** (user-approved third party; 2s `AbortSignal.timeout`, private-IP
      short-circuit "Private network", graceful "Location unavailable"); rows show
      device-type icon, parsed browser·OS (regex `parseUserAgent`, no dep), "This
      device" + 2FA badges, mono IP, relative last-active + absolute signed-in.
      `SecurityActivityCard` = mini personal audit log (newest 25 own rows, All/Security
      filter chips, event icons, severity badges, IP, relative+absolute time).
      Feature layer `$lib/features/account/` (types.ts, helpers.ts — UA parser/geo
      label/private-IP/security-event filter/profile diff, 6 components),
      `$lib/server/queries/account.ts` (fetchMySessions/fetchMyActivity/JWT decode/
      enrichSessions), `AccountSettingsPageState` companion (tab + filter + feed
      re-sync on invalidation). 33 unit tests (helpers + JWT decode).
      check/lint/test(421)/build/advisors: **0 errors, no new warnings**.
- [x] **Timeline module — `/application/timeline` rebuild + the 4 requested improvements** (2026-08-06):
      Ported from filechain's `application/timeline` (stack of ApplicationCards with status
      pipelines, inline remarks, raw-browser status updates + client-side spoofable audit logs,
      client-side team fan-out, zero filtering) and rebuilt to DMVault standards. shadcn
      `collapsible` added. Prompt mixup resolved via clarification: target was the timeline,
      NOT `/account/settings` (already complete).
      `20260806000002_timeline_module.sql` — `application_tasks` + `assigned_to` (FK →
      user_profiles, SET NULL) + `due_date` (date) with partial indexes; `ip_applications` +
      `last_modified_by` + `private.set_last_modified_by()` BEFORE UPDATE trigger
      (`coalesce(auth.uid(), OLD)` — service-role writes keep the previous actor); `api.ip_applications`
      recreated via CREATE OR REPLACE (column appended — grants persist); two-tier
      `api.list_user_names(p_ids)` RPC (applications.view-guarded DEFINER impl + INVOKER wrapper,
      both `search_path=''` — names/roles for collaboration UI without users.view; EXECUTE granted
      on BOTH tiers since the wrapper calls the impl AS the caller). MCP-verified: anonymous
      call → 42501 guard fires, trigger enabled, advisors: **no new warnings**.
      **All 5 mutations are server actions** (old page wrote via the browser client): `updateStatus`,
      `saveRemarks`, `addTask`, `toggleTask` (one-way completion), `deleteTask` — shared
      `requireTimelineEditor` gate (session + applications.edit re-check), strict zod schemas
      (`AddTaskSchema` etc.), RLS reads-before-writes for server-computed audit diffs, audits
      (`Updated Status`/`Edited Remarks` notice, `Added/Completed Task` neutral, `Deleted Task`
      warning), notification fan-out (assignee personal + team via `fetchUserIdsByRoles`,
      assignee excluded from the team copy).
      **The 4 requested improvements**: (1) **toolbar** — debounced live search (title/app #/client
      via sanitized OR-clause + client-id resolution), quick-filter pills (All / **Overdue (N)**
      with live count badge — computed `deadline < today AND status ≠ Completed`, not a DB status /
      7 statuses), team filter Select (System Admin only — RLS scopes everyone else), multi-column
      sort popover (Deadline default asc nulls-last / Created / Title / Client / Status), active-filter
      chips, pagination (10/page, server-side); (2) **List ⇄ Calendar toggle** — `DeadlineCalendar`
      month grid (fixed 6×7, Sunday start): application deadlines as status-HSL chips (deep-links)
      + task due dates as dashed chips, urgency-colored, "+N items" day popover, month nav + Today,
      legend; server fetches lean rows + tasks due within the grid range (app-set scoping — task RLS
      is permission-wide, not team-scoped); (3) **task assignees + due dates** — AddTaskDialog with
      team-first grouped assignee Select + shared DatePicker; assignee/urgency badges on task rows;
      **automated notifications**: on-assignment (server action) + daily cron
      `/api/cron/task-reminders` (CRON_SECRET, service client; buckets overdue/today/tomorrow;
      per-day dedup via user+title+created-today; `Sent Task Reminders` system audit) driven by
      **GitHub Actions** `.github/workflows/task-reminders.yml` (`0 1 * * *` = 9am PHT, user
      decision over vercel.json); (4) **`LastModifiedChip`** — "Last modified by F. Last · 3h ago"
      + micro-history popover (full name, role, absolute+relative time, pre-tracking fallback
      note) fed by the trigger column, zero audit-log reads for non-privileged viewers.
      Feature layer `$lib/features/timeline/` (types.ts — task/user/sort/calendar schemas +
      strict action schemas; helpers.ts — urgency math, calendar grid, user map, assignee
      grouping; form.ts — shared `timelineEnhance` toast+revalidate flow; 11 components),
      `$lib/server/queries/timeline.ts` (parse/fetch page, tasks, calendar, user names),
      `TimelinePageState` companion; `navigation.ts` routeTitles now take precedence over
      sidebar matches (timeline keeps its own title). 27 unit tests (helpers + query parsing).
      check/lint/test(448)/build/advisors: **0 errors, no new warnings**.
- [x] **Backups module — `/settings/backups` Backup & Recovery Center** (2026-08-06):
      Ported from filechain's `settings/backups` (status banner, manual trigger, restore modal,
      log table) and rebuilt to DMVault standards + the requested schedule-control feature.
      `20260806000003_backup_schedule.sql` — singleton `private.backup_schedule` (frequency
      daily/weekly/monthly, ISO day_of_week 1–7, day_of_month 1–28 capped, enabled flag,
      updated_by/updated_at; seeded row; security_invoker api view; SELECT settings.view /
      UPDATE settings.company; no INSERT/DELETE policies). **DB-gated schedule design** (user
      decision over workflow-YAML rewrites): `backup.yml` keeps a FIXED nightly cron
      (`0 2 * * *` = 10am PHT) and its Step 0 psql-reads the schedule row — off-schedule
      nights no-op in seconds; manual dispatches bypass the gate. Workflows ported to DMVault
      infra (postgres.fudnknuvhfdspnlyqlgs via pooler secret, `private.backup_logs` writes,
      pg_dump `-n private -n api -n storage` — storage schema metadata included for full DR,
      rclone ap-northeast-2 endpoint, per-bucket sync of non-public buckets discovered live from
      `storage.buckets` — fixes the legacy `supabase:storage` bucket assumption) + new 31-day R2
      retention pass (`rclone delete --min-age 31d`, post-success only, non-fatal). `restore.yml` gains an
      `include_storage` choice input (default true) + recreates `on_auth_user_created` →
      `private.handle_new_user()` + private/api re-grants. Server layer:
      `$lib/server/queries/backups.ts` (logs limit 50 + schedule), NEW
      `$lib/server/services/github-actions.ts` `dispatchWorkflow()` (fine-grained PAT,
      Actions:write only). Actions: `triggerBackup` (15-min rate limit, pending-log then
      dispatch, failure reverts log), `triggerRecovery` (folder regex-validated, danger audit),
      `updateSchedule` (strict zod, server-computed diff, `Updated Backup Schedule` audit) —
      all settings.company-gated with `get_my_permissions` re-check. UI overhaul:
      `BackupScheduleCard` (frequency Tabs segmented control + conditional day Selects +
      pause/resume + live next-run preview from `computeNextRun`), `ManualBackupCard`,
      `RestoreCard` + `RestoreConfirmDialog` (shadcn Dialog replaces the hand-rolled modal;
      storage-metadata choice), `BackupStatusBanner` (tone-aware last-run health),
      `BackupHistoryTable` (shadcn Table + tone badges + spinner on active, Empty state);
      `BackupsPageState` companion (schedule draft + dirty tracking + dialog state), 30s
      `invalidate('app:backups')` polling while jobs active; sidebar gains "Backups"
      (IconDatabaseExport) under System. 29 unit tests (next-run math incl. weekly/monthly/
      year-rollover edges, due-gates, dirty/diff, snapshot options).
      check/lint/test(477)/build/advisors: **0 errors, no new warnings**.
      MANUAL setup still required: `GITHUB_PAT` (+OWNER/NAME) in `.env`/Vercel; 9 repo secrets
      (SUPABASE_DB_PASSWORD/DB_HOST/S3 key pair, R2 account/key pair/bucket names); R2 buckets
      `dmvault-db-backups` + `dmvault-storage-backups`.
- [x] **Password recovery flow — `/forgot-password` + `/reset-password`** (2026-08-07): Ported
      from filechain and rebuilt to DMVault standards, fixing the legacy error-handling bug
      (raw `fetch('?/action')` + `html.match(/"message":"..."/)` regex scraping never surfaced
      server errors — devalue-serialized action results don't match; every failure showed a
      generic fallback). The rebuild follows the `/setup` pattern: superforms `onSubmit` runs
      the WASM key op, hidden `$form` fields carry the payload, and `$message` renders server
      errors — no manual fetch. `/forgot-password`: enumeration-safe action,
      `resetPasswordForEmail(redirectTo: /auth/confirm?type=recovery)`; success state echoes the
      submitted email. `/reset-password`: self-guarded load (safeGetSession, absent from
      protectedRoutes/authRoutes like `/setup`) fetches own-row recovery material →
      `hasRecoveryKey`; single `resetPasswordSchema` (mode enum `fresh`/`recovery`, passwords-
      match + fresh-requires-public_key refines) + one action branching on mode. UI: shadcn
      Tabs (Recovery Key ⇄ Fresh Start, recovery default + disabled when no material), green
      "File Access Preserved" vs amber "New Encryption Keys" notices, shared extracted
      `RecoveryKeyAck` component (copy + confirm-checkbox acknowledgment; `SetupAccountForm`
      keeps its inline copy — future consolidation candidate). Recovery mode re-wraps the
      EXISTING master key via WASM `recover_and_reencrypt_private_key` (public_key untouched,
      recovery key rotated; the recovery key input is client-only, never posted). Fresh mode
      `generateUserSecret` → RLS own-row UPSERT (no legacy delete+insert window) + service-client
      `file_dek` purge (new `20260807000001_file_dek_service_delete.sql` — GRANT DELETE ON
      api.file_dek TO service_role, mirrors archived_* pattern). Both modes: `same_password`
      friendly mapping, `signOut({scope:'others'})` revocation (user decision — recovery implies
      compromise; matches changePassword), `Changed Password` warning audit ("via recovery
      link"), redirect /dashboard (hooks bounce MFA-enrolled users to verify-2fa). NEW
      `/auth/confirm/+server.ts` ported (server-side PKCE `?code` exchange — verifier lives in
      SSR cookies — + token_hash flow; hash-only links bounce to `/auth/callback` via 3xx
      fragment inheritance); `/auth/callback` `routeByType` now sends `recovery` →
      `/reset-password` (ponytail note resolved). 14 unit tests (4 forgot + 10 reset);
      check/lint/test(491): **0 errors, no new advisor warnings**.
- [x] **AAL2 password-update fix — `/reset-password` + account settings** (2026-08-07): GoTrue
      rejects `updateUser` for MFA-enrolled users unless the session is AAL2 ("AAL2 session is
      required to update email or password when MFA is enabled") — and this app mandates TOTP,
      so BOTH password paths were broken. Two root causes: (1) recovery-link sessions are AAL1;
      `/reset-password` now gates MFA-enrolled users behind a TOTP step first — load checks
      `mfa.getAuthenticatorAssuranceLevel()` (nextLevel aal2 && currentLevel ≠ aal2 →
      `mfaRequired`, key material withheld until elevated), new `verifyMfa` action derives the
      verified factor server-side (never trusts a posted factorId) + challenge/verify elevates
      the session (SSR persists the AAL2 token; page reloads into the form — same pattern
      Supabase Studio uses for forgot-password), `resetPassword` action re-checks AAL
      (defense-in-depth 403) + AAL2-message mapping in `getPasswordErrorMessage`. (2) Settings
      `changePassword` re-verified the current password via `signInWithPassword` on the
      cookie-wired client, which minted a fresh AAL1 session and CLOBBERED the AAL2 one — now
      uses new `createEphemeralClient()` (stateless, no cookies) from `server/supabase/server.ts`.
      UI: verify-2fa-style InputOTP gate on the reset page. 8 new unit tests (18 reset total);
      check/lint/test(499)/prettier: **0 errors**.
- [x] **Client Vault — `/files/[id]`** (2026-08-07): Rebuilt filechain's per-client files page
      with the requested UX overhaul, fixing both stated pain points (manual expand-and-scroll
      file hunting + one-at-a-time dropdown sharing; context-menu revisions + flat revision
      list). Route: UUID guard → lean client profile + `fetchClientVaultApplications` (new —
      adds `team_assigned`/`type_of_invention`) + `fetchFilesForApplications` (new single
      `.in()` query; shared `enrichWithUploaderNames` refactor) + `fetchMyFileDeks`;
      `depends('db:client-vault')`; actions `archiveFile` / `archiveFiles` (batch, zod-validated
      1–100 uuids, RLS-enforced, count-reporting audit) / `updateFileMetadata`. **Fix:** `/files`
      was missing from `protectedRoutes` (whole module unguarded) — added. UX: (1) sticky
      **document toolbar** (`VaultDocumentsToolbar`) — debounced real-time search (file names +
      application titles/numbers; matching an app reveals its files), multi-select category
      chips with live counts, sort popover, expand/collapse-all; search+categories mirror to
      URL (`replaceState`). (2) Multi-select checkboxes on rows + section select-all → floating
      **BatchActionsDock** (BatchRestoreBar pattern): batch Share (reused `ShareAllFilesDialog`
      + new `title`/`scopeLabel` props; `shareAllFilesWithUser` already accepted subsets),
      batch Download (sequential decrypt+save), batch Archive (new `BatchArchiveDialog` →
      `?/archiveFiles`). (3) Per-section **FileDropzone** — instant multi-file encrypted
      uploads, recipients auto-resolved via new pure `resolveTeamRecipients` (uploader +
      `team_assigned` role + System Admins from `list_key_directory`; user decision, matches
      legacy revision recipients), serialized upload queue + `VaultUploadTray` progress;
      dropping a file onto a row pre-fills Add Revision (new `initialFile` prop). (4)
      **VersionLineageSheet** replaces the old text-list drawer: vertical node graph over
      `file_ledger` (version badge, copyable truncated block/file hashes, timestamps, uploader
      names, per-link ✓/✗ from vault-free `verifyLedgerChain`, genesis/current markers) +
      integrity banner + select-two **side-by-side metadata diff** (version, time gap, uploader,
      blob size via best-effort storage list, hashes, chain-link check) — content stays
      ciphertext so the diff is provenance/integrity metadata. 4 mutation dialogs gained an
      `invalidateKey` prop (default `db:application-detail`); folder cards/list now navigate to
      `/files/[id]` ("View Client Details" keeps `/client/[id]`). New: `vault.ts` pure helpers
      (+16 unit tests), `ClientVaultState` companion, 9 components. check/lint/test(515)/build:
      **0 errors**.
- [x] **Sidebar vault-status card** (2026-08-08): the "Zero-knowledge encryption" mini card in
      `AppSidebar.svelte` now shows the live vault session state. New
      `crypto/vault-session.svelte.ts` — global reactive `$state` mirror of the WASM-held unlock
      flag (SSR-safe: `unlock_vault` is browser-only, so it can never be `true` server-side);
      `crypto/vault.ts` writes through at every session boundary (password unlock, `autoUnlock`
      after key bootstrap, `lockVault()` on logout); the sidebar pre-inits WASM and syncs on
      mount (same pattern as `/files/[id]`). Card: emerald dot/icon + "Vault open" vs amber dot
      + "Vault locked", `aria-live="polite"`. check/lint/test(513): **0 errors**.
- [x] **View-permission sidebar filtering + route guard** (2026-08-08): ported filechain's
      view-permission UX gate (`getSidebarGroupsForRole` + layout `canAccessRoute` redirect).
      `navigation.ts` — `NavItem.permission` (strict `.view` key per item, user decision over
      filechain's lenient any-module-key map; array = anyOf for Archives), all 14 items tagged;
      new `filterNavByPermissions()` (drops empty groups), `canAccessRoute()` (narrower overrides
      `/users/add`→users.create, `/invoices/new`→invoices.create,
      `/users/[id]/permissions`→permissions.manage; `/account`+`/logout` always allowed;
      unmapped default-allow — RLS/RPCs remain enforcement), `getDefaultRoute()` (first visible
      nav item, fallback `/account/settings`). `(admin)/+layout.server.ts` guard redirects denied
      users to their default route (user decision over 403; existing per-page 403 gates stay as
      defense-in-depth; fail-open on permissions-RPC error; `url.pathname` dep re-runs per
      navigation). `AppSidebar.svelte` renders the filtered nav. No System Admin bypass needed
      (seeded with all keys, unlike filechain's hardcoded superuser). No DB changes.
      18 unit tests; check/lint/test(549): **0 errors**.
- [x] **`/application/[id]` design overhaul + shared VaultWorkspace** (2026-08-08): detail page
      rebuilt in the `/client/[id]` idiom — nav row (Back to Applications / View Client
      Profile), `ApplicationHeroCard` (icon block, title + StatusBadge + Editing badge,
      client link, recorded/updated dates, 4 stat pills: application #, client email,
      filing date, statutory deadline), `ApplicationActionsToolbar` + floating
      `ApplicationEditDock` (opens the preserved `ReviewChangesDialog` gate;
      `ApplicationActionPanel` deleted), detail sections re-carded. New
      `ProsecutionTimeline` card (Recorded → Filed → Office Action → Published → Statutory
      Deadline → Grant/Completed; date-driven with status back-fill for Filed/Published;
      pure `buildProsecutionMilestones` + `getUpcomingTasks` in `prosecution.ts`; upcoming
      task chips via existing `fetchTimelineTasks` in the load). `DeadlineBadge` countdown
      ("Due in 3 days" / "Due today" / "Overdue by N days" via new `getCountdownLabel` in
      timeline helpers; amber ≤7d, destructive overdue; 60s tick). Shared
      `$lib/shared/components/CopyButton.svelte` (clipboard + sonner toast + tooltip) on
      app number / client email / contact details / IPOPHL link. **Files body extracted**:
      `ClientVaultState` generalized into `$lib/features/files/vault-state.svelte.ts`
      (`VaultWorkspaceState` — config invalidateKey, optional URL mirroring, `uploadCategory`)
      + new `VaultWorkspace.svelte` (toolbar + sections + BatchActionsDock + VaultUploadTray
      + 12 dialogs) consumed by BOTH `/files/[id]` (page slimmed to header + workspace;
      page.svelte.ts deleted) and `/application/[id]` (single "Documents" section via new
      `ApplicationVaultSection` props `showViewLink`/`titleOverride`; new "Upload as"
      category Select threads `p_category` through dropzone uploads). Batch `archiveFiles`
      action added to the application server (vault parity). `ApplicationFiles.svelte`,
      `AddFileDialog.svelte`, `files/state.svelte.ts` deleted. DB:
      `20260808000001_extend_file_category_enum.sql` — `private.file_category` gained
      'Formality' / 'Official Action' / 'Client Correspondence' (applied via MCP).
      18 unit tests added; check/lint/test(569 server + 2 client)/build: **0 errors**.
- [x] **Weekly deadline digest — `deadline-checker` edge function → GitHub Actions cron** (2026-08-11):
      Ported novault's `deadline-checker` edge function (source retrieved live via Supabase MCP)
      to the repo's established cron pattern — user offered an edge function "if much better",
      but DMVault deliberately has zero edge functions (separate Deno deploy pipeline, no shared
      code/tests, still needs an external trigger; the legacy one was even `verify_jwt: false`),
      so it landed as **GitHub Actions → CRON_SECRET endpoint** like the other 3 crons. New
      `/api/cron/deadline-reminders`: non-Completed, non-archived applications with deadline
      overdue-or-within-7-days on the **Asia/Manila** calendar (`todayInManilaISO` — the
      `0 16 * * 0` run is still Sunday in UTC); per-app in-app notifications to the assigned
      team (`team_assigned` = role name) + all System Admins, 6-day re-run dedup
      (user_id+link+title-ilike window); ONE Resend digest email to all recipients via **bcc**
      (user decision — same single API call as the legacy `to:` array, addresses now private)
      through a new generic `sendEmail` in `email.ts` (`sendPasswordResetEmail` refactored onto
      it). Improvements over legacy: UUID `/application/<id>` links (legacy application_number
      links 404 under DMVault's UUID-only routing), one `auth.admin.listUsers()` instead of N+1
      `getUserById`, HTML-escaped interpolations (legacy injected titles raw), HTML+plaintext
      bodies, overdue rows with 'Overdue' badge (user decision), `Sent Deadline Reminders`
      audit entry, 500-on-email-failure so the Action run visibly fails. Pure logic in
      `$lib/server/services/deadline-reminders.ts`; workflow
      `.github/workflows/deadline-reminders.yml` (Monday 12am PHT, user decision) with
      `workflow_dispatch`. 22 unit tests; check/lint/test(620 server): **0 errors**.
- [x] **Filing-date integrity: `/reports` Total Filings not updating** (2026-08-14): User report:
      "This Month" Total Filings stayed flat despite applications being filed; only `created_at`
      was ever recorded. Investigation: `private.get_report_filings_impl` already counts by
      `filling_date` correctly (verified live prosrc) — the gap was the WRITE path: `filling_date`
      was only populated when manually typed in the detail edit form, so filed rows (app-number
      assigned, status ≥ Filing) carried NULL and never counted. Fix migration
      `20260814000002_applications_filling_date_integrity.sql`: (1) BEFORE INSERT/UPDATE trigger
      `private.ip_applications_default_filling_date()` (`SET search_path = ''`) defaults
      `NEW.filling_date := CURRENT_DATE` when filing is evidenced (`application_number IS NOT NULL`
      or status ≥ 'Filing') and no date given — clearing the date on a filed row re-defaults, so
      filing date can never be lost; (2) backfill of already-filed NULL rows with
      `filling_date := updated_at::date` (best proxy for filing moment; created_at = intake).
      MCP-verified live: Aug filings 0 → 2 (Patent 1 + Utility Model 1), Jul 2 → 3; trigger
      behaviors (auto-date on Filing insert, clear-guard, Client Intake untouched, explicit date
      preserved); test rows removed; advisors: no new warnings.
- [x] **Real-time vault file lists (live share/upload across users)** (2026-08-14):
      `20260814000003_files_realtime.sql`: AFTER triggers on `private.file_metadata` (upload,
      revision, rename, archive, delete) and `private.file_dek` (share grant / service-role
      revocation) → `realtime.send(slim_ping, 'files_changed', 'application:<id>:files', private)`
      (`SECURITY DEFINER`, pinned `search_path=''`). Ping-only payload (file_id, application_id,
      kind, op — no names, no grant subject user_id); every cell still arrives through RLS.
      Topic-join gate `private.can_stream_application_files()` (`files.view` + System Admin /
      assigned team / uploader / wrapped-DEK holder — mirrors `file_metadata_select`) enforced
      via RLS `application_files_receive_permitted` on `realtime.messages` (SELECT only, topic
      regex `^application:<uuid>:files$`, no client publish). Client: `VaultFileEventBroadcastSchema`
      + `filesRealtimeTopic()` in `files/types.ts`; `VaultWorkspaceState.syncRealtime()` keeps one
      private channel per application section (diffed set — invalidation re-syncs are no-ops),
      Zod-validated pings debounce 800ms into `invalidate(invalidateKey)`. Wired once in
      `VaultWorkspace.svelte` ($effect + onDestroy), covering BOTH `/files/[id]` and
      `/application/[id]`. 12 new tests in `files/vault-realtime.test.ts`; MCP-verified live
      (2 triggers / 3 functions / 1 policy; topic regex + join-gate smoke-tested); svelte-check:
      **0 errors**; files suite **62/62 passing**.
- [x] **Daily storage integrity scan (ciphertext swap detection)** (2026-08-15):
      `20260815000001_file_integrity_scans.sql` + `20260815000002_integrity_scan_prune_grant.sql`
      (both applied via Supabase MCP) — nullable `private.file_metadata.encrypted_hash`
      (SHA-256 of stored ciphertext; zero-knowledge-safe: verifies blobs without decrypting),
      `private.file_integrity_scans` (run rows) + `private.file_integrity_scan_results`
      (per-file, NO file FK — denormalized so history survives purges), `security_invoker`
      api views SELECT-gated on `files.view` (writes are service-role only), and
      `api.register_file` / `api.register_file_revision` gained defaulted `p_encrypted_hash`
      (old overloads dropped per the PostgREST ambiguity rule). Upload pipeline hashes
      ciphertext with the already-initialized `wasm.hash_file`. Runner-side scanner
      `scripts/integrity-scan.mjs` + `.github/workflows/integrity-scan.yml` (daily 03:00 UTC =
      11:00 PHT, after the nightly backup; `workflow_dispatch` + `--dry-run` input) — pure,
      unit-tested helpers in `scripts/lib/integrity.mjs` (19 tests; vitest `server` project
      now includes `scripts/**/*.test.mjs`). Scanner paginates `api.file_metadata`, downloads
      blobs with 4-way concurrency, classifies verified/mismatch/missing/error/no_baseline,
      batch-inserts results, prunes history >90 days, and on findings writes a `danger` audit
      entry + in-app notification to active System Admins + ONE Resend bcc alert email
      (email shell duplicated in the .mjs helper — plain Node cannot import email-layout.ts).
      `/files` page: "Files Stored" card is now the clickable "Files Scanned" status card
      (latest-run counts + All Verified / Issues Found / Awaiting Scan badge) opening the new
      `ScanHistoryDialog` (20-run pages, lazy per-file results, issues-first ordering,
      Run Scan Now → `runScanNow` action → `dispatchWorkflow('integrity-scan.yml')` with a
      15-min in-flight rate limit, mirroring the manual backup trigger). Live-verified against
      the real project: `--backfill --dry-run` hashed all 13 legacy files, scan dry-run
      classified all 13 as `no_baseline`; svelte-check/lint: 0 errors; **688/688 tests pass**.
      MANUAL (user): run `node scripts/integrity-scan.mjs --backfill` once (TOFU caveat — a
      pre-existing swap becomes the baseline), then set GH secrets `SUPABASE_URL`,
      `SUPABASE_SECRET_KEY`, `RESEND_API_KEY` (+ optional `RESEND_FROM_EMAIL`).
- [x] **Official (user-entered) invoice & receipt numbers** (2026-08-18): DMVault only records
      billing — the real invoice/receipt is issued by the external payment portal, so staff now
      enter the actual document number. `20260818000001_official_document_numbers.sql` —
      nullable `private.invoices.official_invoice_number` + `private.invoice_payments.official_receipt_number`
      (deliberately NOT unique: external systems own those series), and both `api` views
      `CREATE OR REPLACE`d because Postgres expands `SELECT *` at view-creation time (grants
      preserved). The trigger-assigned `invoice_number`/`receipt_number` (`INV-YYYY-…`/`RCT-YYYY-…`)
      are now **system-only IDs** — still generated, immutable, and still the audit-log/activity
      matcher (audit text keeps the system number and appends `(Official #…)` when present).
      `getInvoiceDisplayNumber()`/`getReceiptDisplayNumber()` helpers (official → system fallback)
      now drive every display: list table, quick-view sheet, BIR preview card, detail header
      (+ subtle "System ID" line + pencil → `InvoiceNumberDialog` → `?/updateInvoiceNumber`
      action, `invoices.edit`-gated, server-computed audit diff), cancel dialog, payment history,
      proof lightbox, global search title. Search haystacks (list filter + global search) match
      BOTH numbers; Invoice # sort uses the displayed number. New Invoice form + Record Payment
      dialog gained optional "Invoice #"/"Receipt #" inputs (zod: trim, ≤100 chars, ''→null);
      invoice drafts carry the field with a `.default('')` so v1 drafts stay resumable.
      Unit tests updated (create/payments/invoices suites); also fixed 2 pre-existing
      `svelte/prefer-svelte-reactivity` lint errors in `vault-state.svelte.ts` (plain
      Map/Set → SvelteMap/SvelteSet). MCP-applied to live DB; advisors: no new warnings.
- [x] **`invoice_number`/`receipt_number` become the user-entered official numbers** (2026-08-27):
      Supersedes the 08-18 dual-number approach. `20260827000001_invoice_number_as_primary.sql`:
      backfills any entered `official_invoice_number`/`official_receipt_number` into
      `invoice_number`/`receipt_number`, then drops both `official_*` columns, the
      `trg_generate_invoice_number`/`trg_generate_receipt_number` triggers, the
      `generate_invoice_number()`/`generate_receipt_number()` functions, and both sequences
      (`invoice_number_seq`/`receipt_number_seq`); both `api` views are dropped + `CREATE OR
      REPLACE`d + re-granted. `invoice_number` keeps its existing UNIQUE constraint: the New
      Invoice action now returns `fail(409, 'That invoice number already exists.')` on `23505`.
      Zod schemas make `invoice_number`/`receipt_number` required (trim, ≤100 chars); the
      `getInvoiceDisplayNumber()`/`getReceiptDisplayNumber()` helpers now return the single
      column with no system-ID fallback. Removed the "System ID" line, the pencil
      `InvoiceNumberDialog`, and the `?/updateInvoiceNumber` action; search haystacks (list +
      global) match only the entered number. Record Payment date is constrained to
      ≥ invoice `issue_date` (no backdating): `min` attribute + inline destructive message +
      disabled submit in `RecordPaymentDialog`, and a server-side guard in `recordPayment`
      (`Payment date cannot be before the invoice issue date.`). Tests updated across
      create/payments/invoices suites (required-number + single-number display); svelte-check:
      0 errors; affected suites **90/90 passing**.


## Immediate Next Steps

1. **MANUAL (user)**: Add `api` to Supabase Dashboard → Settings → Data API → Exposed schemas
2. **MANUAL (user)**: Create first user in Dashboard → Auth, then set `role = 'System Admin'`
   in `private.user_profiles` (profile row auto-created by `handle_new_user` trigger)
3. **Set up CI/CD** (GitHub Actions → Vercel)
5. **Port agent rules/skills** from `.agents/` and `.github/instructions/`
6. **Optional**: grant `users.create` to User Admin role if non-System-Admins should invite (see note in Users module entry)
7. **MANUAL (user)**: Add `VERCEL_TOKEN` / `VERCEL_PROJECT_ID` (+ optional `VERCEL_TEAM_ID`)
   to `.env` and Vercel project env vars to light up the `/system/health` Site Analytics
   section; enable Web Analytics + Speed Insights in the Vercel dashboard (scripts already
   injected app-wide); grant `system.health` to other roles via Permissions & Roles if needed
8. **MANUAL (user)**: Wire up the backup pipeline — Cloudflare R2 buckets + API token, Supabase
   DB password / pooler host / storage S3 key pair, fine-grained GitHub PAT (Actions: R&W on
   JLSed/dmvault) → `.env` + Vercel `GITHUB_*`; 9 repo secrets for the workflows (see Backups
   module entry above)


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
