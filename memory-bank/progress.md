# DMVault — Progress

## Status: Pre-Development (Foundation Phase)

### What Works

- Nothing yet — project is being set up from scratch

### What's Been Completed

| Date       | Item                       | Notes                                                                              |
| ---------- | -------------------------- | ---------------------------------------------------------------------------------- |
| 2026-07-27 | Memory Bank initialized    | projectbrief, techContext, systemPatterns, productContext, activeContext, progress |
| 2026-07-27 | Previous codebase analysis | Extracted tech stack, crypto patterns, architecture from C:\filechain              |
| 2026-07-28 | Test coverage audit        | Audited existing tests and documented gaps in testingStatus.md                     |
| 2026-07-28 | Application list page      | Application-module migration (tables/RLS/views/seeds) + `/application` list UI     |
| 2026-07-28 | Application detail page    | `/application/[id]` view/edit + review dialog; `get_team_roles()` RPC migration    |
| 2026-07-29 | Files module (zero-knowledge) | `file_metadata`/`file_dek`/`file_ledger` + storage bucket + WASM vault; Application Files section on `/application/[id]` |
| 2026-07-29 | Mandatory key bootstrap | Recovery-confirmed key setup UI and durable bootstrap-completion state; generated recovery key is never persisted before acknowledgement |
| 2026-07-29 | Client profiles registry page | `/client` registry page with server search, type filter, multi-column sort, quick-view sheet, and soft-archive |
| 2026-07-30 | Client profile detail page | `/client/[id]` detail page with dark hero card, 4 summary pills, two-column edit cards, floating edit dock, Zod validation, and server-computed audit diffs |
| 2026-07-30 | Files page backend | `get_storage_metrics()` RPC migration + Supabase application, `fetchClientFolders` & `fetchStorageMetrics` query functions, `/files` page server loader & `archiveClient` action, and 7 passing Vitest tests |
| 2026-07-30 | Files page frontend UI | Svelte 5 `FilesPageState`, `StorageOverviewHeader`, `FilesDirectoryToolbar`, `ClientFolderGrid` (Image 1), `ClientFolderList` (Image 2), `ArchiveFolderDialog`, and concise `+page.svelte` |
| 2026-07-30 | Security Advisor Lint 0029 cleanup | Hardened stats functions with `has_permission()` checks + split 5 functions into `private.<fn>_impl()` (DEFINER) & `api.<fn>()` (INVOKER) wrappers to clear all advisor lints |
| 2026-08-01 | Complete DB table migration | Migrated remaining 7 tables (`application_tasks`, `company_settings`, `invoices`, `invoice_line_items`, `invoice_payments`, `notifications`, `backup_logs`) into `private` schema with `security_invoker` api views and RLS policies (22/22 legacy tables complete) |
| 2026-08-01 | Dashboard RPCs & rules cleanup | `get_dashboard_application_stats()` & `get_dashboard_revenue_stats()` RPCs applied to `fudnknuvhfdspnlyqlgs`; dashboard frontend refactored with Zod schemas, companion state class, and live DB stats |
| 2026-08-02 | `/setup` set-password page | Invite flow complete: `/auth/callback` routes `type=invite` → `/setup`; invited user's single password sets login AND derives the X25519 master key via WASM; recovery-key acknowledgment → `user_secret` insert with `recovery_confirmed_at`; audit + redirect to `/login/setup-2fa`. 9 unit tests; check/lint/test 0 errors |
| 2026-08-02 | Users module — table, sheet, invite | `/users` list (search/role/status filters, sort, quick-view sheet) + `/users/add` invite form with role-permission cards + unsaved-changes guard; `api.list_users` + `api.list_roles_with_permissions` RPCs. 12 unit tests |
| 2026-08-02 | `/users/[id]/permissions` Edit Access | Additive-only override matrix (locked inherited grants + source badges), role preset sheet, role compare drawer, review-before-commit dialog, create/delete custom roles; `api.get_user_access` RPC + `roles_delete` RLS. 14 unit tests |
| 2026-08-02 | `/users/[id]` profile page (4 tabs) | Shared hero+tab layout (Overview / Permissions & Roles / Assigned Client Cases / Activity & Audit Log); `api.get_user_profile_detail` RPC with effective-permission provenance; edit-in-place with role guards, dirty-state guard, blur validation, archive/restore with audit; collapsible Effective Permissions Preview; Security Summary card. 31 unit tests; check/lint/test(184)/build/advisors 0 errors |
| 2026-08-03 | `/invoices` list page | Ported list page (no `[id]`/`new`, no payment-reminder per user). Users-module in-memory pattern (no migration): `$lib/server/queries/invoices.ts` + `$lib/features/invoices/`. AR Aging Breakdown card (Current/1–30/31–60/60+, clickable buckets → table filter) + rich filter bar (status select, Individual/Corporate toggle, Issue/Due date-range pickers via new shared `DateRangePicker` on bits-ui RangeCalendar, multi-column sort incl. computed Balance). 4 stat cards; row-click quick-view sheet (full BIR breakdown); `/invoices` added to protectedRoutes. 24 unit tests; check/lint/test(208) 0 errors |
| 2026-08-03 | `/invoices/new` creation wizard | Base-table grants fix (42501 root cause) + INV/RCT numbering + payment-sync trigger ported from novault (`20260803000004`). 4 UX enhancements: inline TIN modal, fuzzy-search comboboxes (shared `EntityCombobox`), line-item drag-and-drop, localStorage draft auto-save. Strict `CreateInvoiceSchema`, server-side VAT, `Created Invoice` audit. 43 unit tests; check/lint/test(249)/build/advisors 0 errors |
| 2026-08-03 | `/invoices/[id]` detail page + 3 enhancements | Ported from filechain: BIR preview, payment summary/history, Mark-as-Sent (→ `Issued`) / Record Payment / Cancel actions (invoices.edit-gated, server re-read status guards, audit entries). `20260804000003_payment_proofs_bucket.sql` — private `payment-proofs` bucket (signed URLs, storage RLS by invoices.view/edit, immutable blobs, `{invoice_id}/{uuid}.{ext}` paths; user decision: NOT zero-knowledge). Enhancements: (1) Aging Alert Indicator — "N Days Overdue" badge next to status, computed from due_date for any receivable past due (incl. drift case); (2) `ProofLightbox` — full-screen interactive proof viewer (zoom buttons+wheel, drag-pan, 90° rotate, reset, direct download, keyboard shortcuts); (3) `InvoiceActivityCard` — collapsible audit timeline from api.audit_logs matched by invoice number + event types (icons, severity badges, timestamps, IPs; locked state w/o audit_logs.view). InvoiceSheet "Open Full Invoice" footer; post-create redirect → detail page. 20 unit tests; check/lint/test(271) 0 errors, no new advisors |
| 2026-08-03 | `/settings` Company Details page + 3 enhancements | Ported `settings/company` from filechain; nav renamed to "Company Details". `20260804000004_company_settings_history.sql` — append-only history table + AFTER UPDATE trigger (SECURITY DEFINER, `changed_by = auth.uid()`, valid_from/valid_to windows), RLS SELECT by `settings.view`, api view + base grant. Enhancements: (1) TIN auto-masking — shared `TinInput` + `utils/tin.ts` (3-3-3-3 grouping, 9/12-digit validation), also retrofitted into `ClientTinDialog`; (2) ATP 5-year validity badge (valid/expiring ≤180d/expired) by the date field + preview footer; (3) live BIR invoice preview pane (sticky rail, real-time, Saved/Unsaved indicator). Bonus: Audit & Change History tab (trigger-snapshot timeline, changer names, effective ranges, old→new chips). Edit-in-place + dock + dirty guard; strict zod, server-computed diff, `Edited Company Settings` audit. 30 unit tests; check/lint/test(301) 0 errors, no new advisors |
| 2026-08-04 | `/reports` hub + preset chips & optimistic live preview | Ported from filechain. `20260804000005_reports_module.sql` + `…000006` wrapper search_path pin — 3 two-tier aggregate RPCs (`get_report_filings`, `get_report_client_stats`, `get_report_audit`), aggregates-only across the RLS boundary; guards `reports.view` (+ `audit_logs.view` for integrity → locked card for Finance Officer). Enhancements: (1) preset chips (This Month/Last Month/This Quarter/YTD/Last 30/Last 90 + Specific Month shadcn Select + Custom DateRangePicker); (2) optimistic live preview — no Generate button, same-route goto(keepFocus/noScroll) URL-driven refetch, previous payload dimmed + "Updating report…" pill in-flight. Prev-window fix (calendar-month vs equal-length window). Hand-rolled SVG/CSS charts (dashboard language), 3 document previews, ported PdfReportBuilder + 3 narrative builders + logo asset; `reports.generate`-gated export + `?/logExport` audit entry. `/reports` added to protectedRoutes. 40 unit tests; check/lint/test(339) 0 errors, no new advisors |
| 2026-08-05 | `/archive` hub + purge cron + 5 enhancements | Ported `settings/archived` from filechain as a unified top-level hub (user decision over per-entity tabs). `20260805000001_archive_module.sql` — 3 archived views (security_invoker, service_role-only SELECT/DELETE hard-delete surface), `api.list_archived_items()` (permission-filtered, relational context: file→app+client names, linked archived id sets), `api.restore_archived_items(jsonb)` (transactional topological batch restore with per-item skip reasons), `archive.purge` seed (System Admin only). Enhancements: fuzzy search + category chips (Expiring <7d/Clients/Applications/Files) + multi-column sort; ExpiringAlertCard (≤7d spotlight + review shortcut); Delete Permanently (purge-gated, typed DELETE, cascade disclosure, danger audit); multi-select + BatchRestoreBar/Dialog (auto-includes archived parents, disclosed) + RestoreResultDialog; dependency-aware RestoreItemDialog (parent restore + 1-click child cascade). Cron `/api/cron/purge-archived` (CRON_SECRET, daily via new vercel.json) sharing `services/archive-purge.ts` (RESTRICT-safe order, application-files blob removal, system audit, deduped System-Admin digests). Entity pages gained "View Archived" deep links. 27 unit tests; check/lint/test(368)/build 0 errors, no new advisors |
| 2026-08-05 | `/system/health` rebuild + 4 gap fixes + Vercel Analytics | Ported `system-health` from filechain, rerouted `/system-health` → `/system/health`, removed the manual API Latency Test card. `20260805000002_system_health_module.sql` — `private.health_samples` (8-day retention), two-tier `api.get_system_metrics()` (ported from novault + storage aggregates) & `api.get_health_trends()` (24h/7d windows), `api.health_ping()`, service_role-only `api.record_health_sample()`, `system.health` permission seed (System Admin only). Gap fixes: (1) auto-poll 15s/30s/60s with live pulse dot + header countdown bar (SystemHealthPageState 1s ticker → invalidate + browser /api/ping overlay); (2) 24h/7d sparklines (Query Latency / Active DB Connections / API Ping RTT) fed by 15-min cron `/api/cron/health-sample` + live overlay; (3) sample-based uptime badges (24h/7d) + expandable Recent Platform Incidents log per platform (Atlassian Statuspage incidents.json); (4) storage meter vs **100 GB** with amber@80%/red@95% threshold ticks + alert states + deduped-per-day cron notifications to System Admins. Vercel Web Analytics + Speed Insights injected app-wide; Analytics section (visitors, pageviews, daily trend, top pages, referrers, countries, devices, OS, web-vitals p75 cards) via Vercel REST API with setup/error states (VERCEL_TOKEN/PROJECT_ID/TEAM_ID env). 21 unit tests; check/lint/test(389)/build 0 errors, no new advisors |
| 2026-08-06 | `/account/settings` — Account Settings + Active Sessions & personal audit log | Ported filechain's root `settings/` account page (password change, 2FA swap, recovery key) with design overhaul: two tabs (Security / Sessions & Activity), dropdown-only nav (no sidebar; new `routeTitles` fallback in navigation.ts), `/account` in protectedRoutes. `20260806000001_account_settings.sql` — two-tier `api.list_my_sessions()` (caller-definer impl over `auth.sessions`, lint-0029 exception class) + `audit_logs_select_own` policy (users read their OWN audit trail via the existing api view). New: Active Sessions card (regex UA parser, current-session JWT `session_id` match, ipwho.is GeoIP w/ 2s timeout + private-IP short-circuit, confirm-gated Revoke All Other Sessions via `signOut({scope:'others'})`), Security Activity card (own audit feed, All/Security chips). Profile card self-edit (strict allowlist — no role/status; server-computed `Edited Account` diff). Password change now re-wraps key AND revokes other sessions (modern flow); recovery-key regen now audited. 33 unit tests; check/lint/test(421)/build 0 errors, no new advisors |
| 2026-08-06 | `/application/timeline` rebuild + 4 improvements (filter toolbar, calendar view, task assignees+due dates, last-modified chip) | Ported filechain's `application/timeline` and rebuilt to DMVault standards (all 5 mutations now server actions with strict zod + RLS + server-computed audit diffs + server fan-out; old page used raw browser writes + spoofable client audit logs). `20260806000002_timeline_module.sql` — tasks + `assigned_to`/`due_date`, `ip_applications.last_modified_by` + BEFORE UPDATE trigger (`coalesce(auth.uid(), OLD)`), `api.ip_applications` CREATE OR REPLACE with appended column, two-tier `api.list_user_names` RPC (applications.view-guarded; EXECUTE on both tiers; anonymous → 42501). Improvements: (1) toolbar — debounced search (title/app#/client), status pills incl. computed Overdue (N) count, admin team filter, multi-sort popover (deadline default), chips, server pagination; (2) List ⇄ Calendar toggle — `DeadlineCalendar` 6×7 month grid with status-HSL deadline chips + dashed task-due chips, day popovers, month nav; (3) task assignees (team-first Select) + due dates (shared DatePicker) + automated notifications — on-assignment + daily `/api/cron/task-reminders` (overdue/today/tomorrow buckets, per-day dedup, system audit) via GitHub Actions workflow (9am PHT, user decision); (4) `LastModifiedChip` micro-history popover fed by the trigger column. 27 unit tests; check/lint/test(448)/build 0 errors, no new advisors |
| 2026-08-06 | `/settings/backups` — Backup & Recovery Center + DB-gated schedule control | Ported filechain's `settings/backups` with design overhaul: schedule card (daily/weekly/monthly/paused via Tabs + Selects, live next-run preview), manual backup, disaster-restore dialog with storage-metadata choice, status banner, history table. `20260806000003_backup_schedule.sql` — singleton schedule row (SELECT settings.view / UPDATE settings.company). `backup.yml`/`restore.yml` ported: fixed nightly cron + psql schedule gate (user decision over YAML rewrites), pg_dump private+api+storage, `private.backup_logs` writes, ap-northeast-2 rclone, 31-day R2 retention, include_storage restore input, `private.handle_new_user()` trigger recreate. New `$lib/server/services/github-actions.ts` dispatch service (fine-grained PAT, Actions:write only). All actions settings.company-gated + audited. 29 unit tests; check/lint/test(477)/build 0 errors, no new advisors |
| 2026-08-07 | `/forgot-password` + `/reset-password` — password recovery flow | Ported from filechain with design overhaul + the error-handling bug fix (legacy raw-fetch + regex scraping of devalue-serialized action results never surfaced server errors; rebuild uses the `/setup` superforms pattern — WASM key op in `onSubmit`, hidden `$form` payload, `$message` error Alert). Enumeration-safe forgot action; reset page: shadcn Tabs (recovery-key re-wrap preserving file access ⇄ fresh keypair), extracted `RecoveryKeyAck` acknowledgment step, single mode-branching action with RLS own-row upsert (no delete+insert window), service-client `file_dek` purge on fresh reset (new `20260807000001_file_dek_service_delete.sql` grant), `same_password` mapping, other-session revocation, `Changed Password` audit. NEW `/auth/confirm/+server.ts` (server-side PKCE + token_hash, hash-link 3xx fragment hand-off); `/auth/callback` routes recovery → `/reset-password`. 14 unit tests; check/lint/test(491) 0 errors, no new advisors |


| 2026-08-07 | `/files/[id]` Client Vault + UX overhaul | Rebuilt filechain's per-client files page: per-application collapsible sections with integrated encrypted drag-and-drop dropzones (auto team+admin recipients), sticky document toolbar (real-time search across files+apps, category chips with counts, sort, expand/collapse-all), row multi-select + floating BatchActionsDock (batch share/download/archive), VersionLineageSheet node graph (hash-chained ledger blocks, per-link verification, side-by-side metadata diff). New queries `fetchClientVaultApplications`/`fetchFilesForApplications`; batch `archiveFiles` action; `/files` added to protectedRoutes (was unguarded); folder cards now open the vault. 16 unit tests; check/lint/test(515)/build 0 errors |
| 2026-08-08 | View-permission sidebar filtering + route guard | Ported filechain's UX gate: `NavItem.permission` drives `filterNavByPermissions()` (sidebar hides unpermitted items + empty groups) and `canAccessRoute()` in the `(admin)/+layout.server.ts` guard (redirects denied users to first permitted page, `/account/settings` fallback). Strict `.view` semantics (user decision) with narrower overrides for `/users/add`, `/invoices/new`, `/users/[id]/permissions`; existing per-page 403 gates stay as defense-in-depth. 18 unit tests; check/lint/test(549) 0 errors |
| 2026-08-08 | `/application/[id]` overhaul + shared VaultWorkspace | Detail page aligned to the `/client/[id]` pattern (hero card w/ 4 stat pills, actions toolbar, floating edit dock; review-dialog gate preserved). New `ProsecutionTimeline` milestone card (date fields + status back-fill + open-task chips), `DeadlineBadge` countdowns (`getCountdownLabel`), shared `CopyButton` w/ toast on app #/email/contacts/IPOPHL. Files body globalized: `VaultWorkspaceState` + `VaultWorkspace.svelte` now drive both `/files/[id]` and `/application/[id]` (search, category chips, multi-select batch share/download/archive, drag-drop uploads w/ "Upload as" category picker, upload tray, 12 dialogs — one source). Batch `archiveFiles` action added to the application server; legacy `ApplicationFiles`/`AddFileDialog`/`FilesState`/`ApplicationActionPanel` deleted. `private.file_category` extended (Formality, Official Action, Client Correspondence) via `20260808000001_extend_file_category_enum.sql`. 18 new unit tests; check/lint/test(569)/build 0 errors |
| 2026-08-11 | Weekly deadline digest (`deadline-checker` port) | Ported novault's `deadline-checker` edge function (via Supabase MCP) to `/api/cron/deadline-reminders` + `.github/workflows/deadline-reminders.yml` (weekly Monday 12am PHT + manual dispatch) following the GH Actions → CRON_SECRET cron pattern — no edge function (user-approved: zero edge functions in DMVault by design). Overdue + next-7-day deadlines on the Manila calendar; in-app notifications to assigned team + System Admins with 6-day re-run dedup; ONE Resend digest email to all recipients via bcc (single API call, addresses private) through new generic `sendEmail` in `email.ts`. Fixes legacy flaws: UUID links (app-number links 404), batched `listUsers` email resolution (was N+1), HTML escaping, plaintext body, `Sent Deadline Reminders` audit, loud 500 on email failure. 22 unit tests; check/lint/test(620 server) 0 errors |
| 2026-08-14 | Filing-date integrity fix (reports Total Filings stale) | Root cause: `/reports` Monthly Filing Report correctly counts by `filling_date`, but filed applications kept `filling_date = NULL` (only set when typed into the detail form), so filings never registered — rows only carried `created_at`. `20260814000002_applications_filling_date_integrity.sql` — BEFORE INSERT/UPDATE trigger `private.ip_applications_default_filling_date()` defaults `filling_date := CURRENT_DATE` when filing is evidenced (application_number present or status >= Filing) and no date supplied (also re-defaults if cleared); one-time backfill of filed rows with `updated_at::date` proxy. Live-verified: Aug filings 0 -> 2, 4 trigger behaviors, test rows cleaned, no new advisors |
| 2026-08-15 | Daily storage integrity scan (ciphertext swap detection) | `20260815000001_file_integrity_scans.sql` + `20260815000002_integrity_scan_prune_grant.sql` (applied via Supabase MCP): nullable `file_metadata.encrypted_hash` (ciphertext SHA-256, zero-knowledge-safe), `private.file_integrity_scans` + `_results` history tables (no file FK — survives purges), `files.view`-gated api views, `register_file`/`register_file_revision` gained `p_encrypted_hash` (old overloads dropped per PostgREST rule). Runner-side scanner `scripts/integrity-scan.mjs` (GH Actions `integrity-scan.yml`, daily 03:00 UTC after backup; pure helpers in `scripts/lib/integrity.mjs`) downloads every non-archived blob, classifies verified/mismatch/missing/error/no_baseline, prunes >90d history, fans findings out via danger audit + in-app admin notification + ONE Resend bcc alert email. Upload pipeline hashes ciphertext via `wasm.hash_file`. `/files` page: "Files Stored" card → clickable "Files Scanned" status card + new `ScanHistoryDialog` (run list, lazy per-file results, Run Scan Now → `dispatchWorkflow` mirroring manual backup). Live-verified: 13 legacy files backfill-dry-run + scan-dry-run clean; check/lint/test(688) 0 errors. MANUAL: `node scripts/integrity-scan.mjs --backfill` + GH secrets `SUPABASE_URL`, `SUPABASE_SECRET_KEY`, `RESEND_API_KEY` |
| 2026-08-20 | Email-code 2FA ("Other way to verify") | Alternative second factor to TOTP at `/login/verify-2fa`: "Other way to verify" toggle → 6-digit email code (Resend `sendLoginCodeEmail`). `20260820000001_email_otp_second_factor.sql`: `private.email_otp_codes` (deny-all RLS), `api.issue_email_otp`/`api.verify_email_otp` (SECURITY INVOKER, `search_path=''`, service_role-only, 5-min single-use, 5 attempts, 60s throttle). HMAC step-up cookie `dmvault_email_mfa` (`$lib/server/services/step-up.ts`, `DMVAULT_MFA_SECRET`) accepted by `hooks.server.ts` alongside AAL2; cleared on logout. 10 unit tests; check/lint/test(713) 0 errors; advisors: no new warnings. MANUAL: set `DMVAULT_MFA_SECRET` in Vercel |


### What's Left to Build

#### Phase 1: Foundation

- [x] Initialize SvelteKit project with TypeScript strict mode
- [x] Configure Tailwind CSS 4 + shadcn-svelte
- [x] Set up Rust/WASM crypto module (improved from filechain)
- [x] Create new Supabase project for DMVault
- [x] Set up ESLint + Prettier + svelte-check
- [x] Configure Vite with WASM plugin
- [x] Port `.agents/` rules and skills from filechain
- [x] Port `.github/instructions/` coding guidelines
- [ ] Set up GitHub Actions CI/CD

#### Phase 2: Core Infrastructure

- [x] Database schema design (all 22 tables implemented in `private` schema with `api` views)
- [x] RLS policies for all tables (zero permissive `USING(true)` policies)
- [ ] Auth flows (login, register, password reset, MFA setup/verify)
- [ ] Two-tier session management in hooks.server.ts
- [ ] Supabase client services (browser, server, admin)

#### Phase 3: Encryption Pipeline

- [x] Master key generation + recovery key (mandatory, recovery-confirmed setup UI)
- [x] File encryption (single recipient)
- [x] File encryption (multi-recipient)
- [x] File decryption
- [x] DEK re-encryption for file re-sharing
- [x] SHA-256 integrity verification


#### Phase 4: Admin Panel

- [x] Dashboard with metrics (`/dashboard` with live DB RPC stats, bento grid layout, and Svelte 5 runes state class)
- [x] Client registry & search (`/client` listing page and `/client/[id]` detail page)
- [x] IP application tracking
- [x] File management (upload, download, share, archive — within `/application/[id]`)

- [ ] Invoice generation + PDF export
- [ ] Audit log viewer
- [x] User/permission management (`/users` list + invite, `/users/[id]` 4-tab profile, `/users/[id]/permissions` Edit Access)
- [ ] System health monitoring
- [x] Reports (`/reports` hub — 3 report types via aggregate RPCs, preset chips + optimistic live preview, PDF export)

#### Phase 5: Polish & Deploy

- [ ] E2E test coverage
- [ ] WCAG 2.2 AA accessibility audit
- [ ] Performance optimization
- [ ] Vercel deployment with cron jobs
- [ ] Production monitoring

### Known Issues / Risks

| Risk                                            | Mitigation                                                      |
| ----------------------------------------------- | --------------------------------------------------------------- |
| Hardcoded pepper in Argon2 KDF (from filechain) | Replace with per-user random salt only, or use env-based pepper |
| Iterative RLS fixes needed in filechain         | Design RLS policies upfront with the schema, not as patches     |
| Service-role permission bugs in filechain       | Follow least-privilege from day one; audit grants in migrations |
| WASM build complexity                           | Document build steps; add `prebuild` npm script                 |

### Evolution of Decisions

- **2026-07-27**: Confirmed same tech stack as filechain (SvelteKit, Supabase, Rust/WASM).
  Focus is on clean architecture and security-first foundation, not technology changes.
- **2026-07-27**: Scope narrowed — client portal deprecated. DMVault is employee-only;
  staff perform all operations on behalf of clients.
- **2026-07-27**: Argon2 pepper kept as env-based server-side secret (not hardcoded in source).
- **2026-07-27**: New Supabase project named `dmvault` — not reusing novault.
- **2026-07-27**: Timeline set — 1 month for 90% MVP replacement. DMVault is a 100% replacement
  of the old system (filechain/novault), which remains live until cutover.
- **2026-07-27**: Schema architecture decided — `private` + `api` two-schema design. Tables in
  `private` (unreachable via Data API), SECURITY INVOKER views/functions in `api`. Directly
  addresses 40+ security advisor findings from live novault project audit.
- **2026-07-27**: Frontend architecture decided — feature-colocation (`$lib/features/`),
  `$lib/server/` for build-enforced server-only code, size budgets (pages ≤150 lines,
  components ≤300 lines), companion `page.svelte.ts` mandatory for stateful pages, state
  placement ladder (`$state.raw`, `createContext` over module state). Based on structural
  audit of filechain: god pages up to 33.8KB, 1 `.svelte.ts` in entire codebase, component
  taxonomy chaos, 7 overlapping file utils.
