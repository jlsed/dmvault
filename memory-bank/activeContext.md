# DMVault — Active Context

## Current State

**Feature rebuild is complete.** All admin modules scoped for the 1-month MVP are shipped and
running: authentication (login + email/TOTP 2FA + password reset/recovery), dashboard,
`/application` list + detail, zero-knowledge Application Files + `/files/[id]` Client Vault,
`/client` + `/client/[id]` registry, `/forms` intake wizard, real-time notifications,
`/users` (+ `/users/add` invite, `/users/[id]` 4-tab profile, `/users/[id]/permissions`),
`/invoices` (+ `/invoices/new`, `/invoices/[id]`), `/settings` (Company Details + Backups),
`/reports`, `/archive`, `/system/health`, `/account/settings`, `/application/timeline`, and
`/audit-logs`. Remaining work is non-feature: CI/CD, E2E coverage, WCAG, performance tuning,
and production monitoring.

Supabase project: `dmvault` (`fudnknuvhfdspnlyqlgs`, ap-northeast-2).

## Recently Completed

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
- **UI**: shadcn-svelte + Tailwind CSS 4.
- **Scope**: employee-only — no client-facing portal.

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

- CI/CD (GitHub Actions → Vercel).
- E2E (Playwright) coverage; WCAG 2.2 AA audit; performance tuning; production monitoring.
- (Optional) scrub the already-saved tainted row(s) in `client_profiles` / `ip_applications`,
  and extend the injection guard to staged `file.name` values.
