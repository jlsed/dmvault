# DMVault — Project Brief

## What is DMVault?

DMVault is a secure web application built for **DMV IP Consultancy**, a company specializing in
intellectual property (IP) services. The platform is **employee-only** — there is no client-facing
portal. It serves two primary functions:

1. **Secure File Vault** — Zero-knowledge encrypted storage for sensitive client documents
   (patents, trademarks, legal filings). All encryption/decryption happens client-side via
   Rust-compiled WebAssembly. The server never sees plaintext content or encryption keys.

2. **IP Consultancy Back Office** — A full admin panel for managing clients, IP applications,
   invoices, reports, audit logs, and user permissions. Staff track application status,
   manage billing, and generate reports on behalf of clients.

## Project History

DMVault is a **from-scratch rebuild** of two earlier projects:

| Previous Name | Role                                                    |
| ------------- | ------------------------------------------------------- |
| **filechain** | The SvelteKit application (`package.json` name)         |
| **novault**   | The Supabase project (`novault (jmssaxzzkiinggkburfc)`) |

The previous codebase was iteratively patched over time, leading to accumulated technical debt —
particularly in RLS policy design, service-role permissions, and architectural consistency.
DMVault starts clean with the same proven tech stack but a deliberate, security-first foundation.
The previous system remains live until DMVault achieves 100% replacement — this is a full
cutover, not an incremental upgrade.

**Timeline**: 1-month MVP target met — the feature rebuild is complete. Remaining work is
CI/CD, E2E coverage, WCAG, performance tuning, and production monitoring.

## Core Requirements

### Security (Non-Negotiable)

- **Zero-knowledge encryption**: All file content encrypted/decrypted client-side only
- **Hybrid encryption**: X25519 ECDH key exchange + AES-256-GCM for file and key encryption
- **Master key protection**: Argon2id password-based key derivation with recovery key support
- **MFA enforcement**: TOTP-based 2FA required for all authenticated sessions (AAL2)
- **Row Level Security**: RLS policies on every table, SECURITY INVOKER views preferred
- **Audit logging**: All sensitive operations tracked in append-only audit log

### Functional Scope

- **Admin panel**: Dashboard, client management, IP application tracking, invoicing,
  reports, file management, audit logs, user/permission management, system health monitoring
- **Authentication**: Login, password reset, MFA setup/verify, role-based access control
- **File operations**: Upload (encrypted), download (decrypted), share with per-recipient keys,
  re-share via DEK re-encryption, delete with audit trail

### Architecture Principles

- SvelteKit 2 file-based routing with route groups: `(admin)`, `(landing)` — no `(client)` group
- Server-side logic in `+page.server.ts` / `+server.ts` — no separate action files
- Services layer in `$lib/services/` for Supabase, email, PDF, permissions, etc.
- Form actions with `use:enhance` preferred over manual `fetch` for mutations
- Rust WASM module handles ALL cryptographic operations — never in JavaScript

## Tech Stack (Locked)

| Layer      | Technology                                                        |
| ---------- | ----------------------------------------------------------------- |
| Framework  | SvelteKit 2 + Svelte 5 (runes)                                    |
| Language   | TypeScript 5 (strict mode)                                        |
| Styling    | Tailwind CSS 4 + shadcn-svelte                                    |
| Backend    | Supabase (Postgres + Auth + Storage)                              |
| Crypto     | Rust → WebAssembly (aes-gcm, x25519-dalek, argon2, sha2, zeroize) |
| Testing    | Vitest (unit) + Playwright (e2e)                                  |
| Deployment | Vercel (adapter-auto)                                             |

## Success Criteria

1. Clean, consistent architecture with no legacy patterns carried over
2. RLS policies and service-role grants designed correctly from day one
3. Encryption pipeline is testable, auditable, and follows the zero-knowledge invariant
4. All admin workflows functional with proper auth/MFA enforcement
5. Memory Bank maintained as the single source of truth for project context
