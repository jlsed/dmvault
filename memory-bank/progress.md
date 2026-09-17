# DMVault — Progress

## Status: Feature Rebuild Complete — Hardening & Maintenance

### What Works

All admin modules are built and functional: auth (login/2FA/password reset), dashboard,
application list/detail + timeline, zero-knowledge files & client vault, client registry,
intake wizard (`/forms`), users & permissions, invoices, settings (+ backups), reports,
archive, system health, account settings, and audit logs.

### Remaining Work

- Root account RC-1…RC-7 (design documented in `memory-bank/rootAccount.md`)
- CI/CD (GitHub Actions → Vercel)
- E2E (Playwright) coverage; WCAG 2.2 AA; performance tuning; production monitoring

### Recent Milestones

| Date       | Item                                       | Notes |
| ---------- | ------------------------------------------ | ----- |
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
