# DMVault — Technical Context

## Tech Stack

### Frontend

| Technology           | Version | Purpose                                                                   |
| -------------------- | ------- | ------------------------------------------------------------------------- |
| SvelteKit            | 2.x     | Full-stack framework (file-based routing, SSR, form actions)              |
| Svelte               | 5.x     | UI framework — **runes only** (`$state`, `$derived`, `$props`, `$effect`) |
| TypeScript           | 5.x     | Strict mode, full type safety                                             |
| Tailwind CSS         | 4.x     | Utility-first styling                                                     |
| shadcn-svelte        | latest  | UI component library (aliased to `$lib/shadcn`)                           |
| bits-ui              | 2.x     | Headless UI primitives (underlying shadcn-svelte)                         |
| mode-watcher         | 1.x     | Dark/light mode detection                                                 |
| svelte-sonner        | 1.x     | Toast notifications                                                       |
| vaul-svelte          | 1.x     | Drawer/sheet components                                                   |
| layerchart + d3      | 2.x     | Data visualization for dashboards/reports                                 |
| sveltekit-superforms | 2.x     | Form handling with validation                                             |
| valibot / zod        | latest  | Schema validation (used with superforms)                                  |
| @lucide/svelte       | latest  | Icon library                                                              |

### Backend (Supabase)

| Technology              | Purpose                                      |
| ----------------------- | -------------------------------------------- |
| `@supabase/ssr`         | Server-side rendering auth client            |
| `@supabase/supabase-js` | Supabase JS client                           |
| Supabase Auth           | Email/password + TOTP MFA (AAL2 enforcement) |
| Supabase Postgres       | Primary database with Row Level Security     |
| Supabase Storage        | Encrypted file blob storage                  |

**Database conventions (`private` + `api` architecture):**

- `private` schema: ALL tables, RLS enabled, NOT exposed to Data API (unreachable via PostgREST)
- `api` schema: views + functions only, the sole client-facing interface
- `public` schema: left empty, default privileges revoked
- ALL views use `WITH (security_invoker = on)` — no SECURITY DEFINER views ever
- `SECURITY DEFINER` only when absolutely necessary, with pinned `search_path`,
  `REVOKE ALL FROM PUBLIC`, `GRANT EXECUTE` to `authenticated` only
- Schema changes via migrations only — never manual DDL on staging/production
- Auth function calls in RLS policies wrapped in scalar subqueries: `(SELECT auth.uid())`
- RLS policies always use `TO authenticated` clause + ownership/permission checks —
  never `USING (true)` (filechain had 20+ permissive policies; DMVault has zero)
- Grants bundled in the same migration as the objects they apply to
- Client queries use `supabase.schema('api')` or per-query `.schema('api')`

### Cryptography (Rust → WebAssembly)

| Crate                          | Purpose                                                            |
| ------------------------------ | ------------------------------------------------------------------ |
| `aes-gcm`                      | AES-256-GCM authenticated encryption for files and DEKs            |
| `x25519-dalek`                 | X25519 ECDH key exchange (hybrid encryption)                       |
| `argon2`                       | Argon2id password-based key derivation (64MB memory, 3 iterations) |
| `sha2`                         | SHA-256 file integrity hashing                                     |
| `hkdf`                         | Key derivation function                                            |
| `zeroize`                      | Secure memory erasure for key material                             |
| `wasm-bindgen`                 | Rust ↔ JavaScript FFI bindings                                     |
| `serde` + `serde-wasm-bindgen` | Structured data serialization across WASM boundary                 |
| `getrandom` (js feature)       | Cryptographically secure randomness in browser                     |

**Build commands:**

```bash
npm run build:wasm        # Production WASM build
npm run build:wasm-dev    # Development WASM build (unoptimized)
```

- Rust source: `rust/src/`
- WASM output: `src/lib/pkg/` (imported via `$lib/pkg/rust`)
- Vite plugin: `vite-plugin-wasm` (requires top-level await)

### Other Dependencies

| Package           | Purpose                                        |
| ----------------- | ---------------------------------------------- |
| jsPDF             | Client-side PDF generation (invoices, reports) |
| qrcode            | QR code generation (MFA/TOTP setup)            |
| @vercel/analytics | Web analytics                                  |

### Development Tools

| Tool                                   | Purpose                        |
| -------------------------------------- | ------------------------------ |
| Vite 7                                 | Build tool and dev server      |
| ESLint 10 + typescript-eslint          | Linting                        |
| Prettier 3 (+ svelte/tailwind plugins) | Formatting                     |
| svelte-check                           | Type checking for Svelte files |
| Vitest 4                               | Unit testing                   |
| Playwright                             | E2E testing                    |
| wasm-pack                              | Rust → WASM compilation        |

### Deployment

- **Vercel** with `@sveltejs/adapter-auto`
- Cron job configured in `vercel.json` (`/api/cron/cleanup` — daily at midnight)
- Environment variables managed via Vercel dashboard + `.env` for local dev

## Development Setup

### Prerequisites

1. Node.js + npm
2. Rust toolchain: `curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y`
3. wasm-pack: `curl https://rustwasm.github.io/wasm-pack/installer/init.sh -sSf | sh`
4. `rustup component add rust-analyzer rust-src`

### Getting Started

```bash
npm install
npm run build:wasm    # Must run before dev
npm run dev           # Starts on localhost:5173 (with --host)
```

### Environment Variables

Required categories (values stored in `.env`, never committed):

- `PUBLIC_SUPABASE_URL` — Supabase project URL
- `PUBLIC_SUPABASE_PUBLISHABLE_KEY` — Supabase publishable (public) key
- `SUPABASE_SECRET_KEY` — Supabase secret / service-role key (server-only, never exposed to client)
- `APP_URL` — Public app origin, used by scripts (`bootstrap-root.mjs` invite/redirect links,
  `integrity-scan.mjs` alert links). It must match an origin in the Supabase
  **Redirect URLs** allow-list, otherwise GoTrue silently rewrites auth email links to the
  project Site URL (a page that cannot consume the tokens).

## Project Structure (Target)

```
e:\DMVault\
├── memory-bank/           # This Memory Bank
├── rust/                  # Rust source for WASM crypto module
│   ├── Cargo.toml
│   └── src/
│       ├── lib.rs              # Shared utilities (KEK derivation, hashing, hex)
│       ├── masterkey_generator.rs  # Master key creation + recovery key
│       ├── masterkey_decryptor.rs  # Master key decryption
│       ├── encrypt_file.rs     # File encryption (single & multi-recipient)
│       ├── decrypt_file.rs     # File decryption
│       └── block_signature.rs  # File integrity/block signatures
├── src/
│   ├── app.html
│   ├── app.d.ts
│   ├── hooks.server.ts     # Auth session management + route guarding
│   ├── lib/
│   │   ├── server/         # SERVER-ONLY (SvelteKit build-enforced)
│   │   │   ├── supabase/   #   server client + service-role admin client
│   │   │   ├── queries/    #   typed DB query functions (one file per domain)
│   │   │   └── services/   #   external integrations (email, pdf, audit)
│   │   ├── services/       # Browser-safe ONLY (supabase browser client)
│   │   ├── features/       # Domain-colocated: files, clients, applications,
│   │   │                   #   invoices, users, audit-logs, security, reports
│   │   │                   #   each: components/ + state.svelte.ts + types.ts
│   │   │                   #   (+ crypto/ for files)
│   │   ├── shared/         # Cross-domain UI: DataTable, Pagination, ConfirmDialog,
│   │   │                   #   table.svelte.ts (TableState<T>)
│   │   ├── shadcn/         # shadcn-svelte components (vendor)
│   │   ├── constants/      # routes.ts, navigation.ts, status.ts (split by purpose)
│   │   ├── types/          # database.generated.ts (supabase gen types) only
│   │   ├── utils/          # Generic helpers ONLY (formatter, cn) — no domain code
│   │   ├── assets/         # Static assets
│   │   └── pkg/            # Compiled WASM (do not edit manually)
│   └── routes/
│       ├── (landing)/      # Public pages (login, register, etc.)
│       ├── (admin)/        # Admin panel routes (employee-only, no client portal)
│       │   └── <route>/
│       │       ├── +page.server.ts   # load + form actions
│       │       ├── +page.svelte      # composition only (≤ ~150 lines)
│       │       └── page.svelte.ts    # companion state class (mandatory for
│       │                             #   pages with filter/sort/dialog logic)
│       └── api/            # API endpoints (+server.ts)

├── supabase/
│   └── migrations/         # Database migrations (sequential, never manual)
├── static/                 # Static files
├── e2e/                    # Playwright E2E tests
├── .agents/                # AI agent rules and skills
└── .github/
    ├── instructions/       # Coding guidelines for AI assistants
    └── workflows/          # CI/CD (ci.yml, backup.yml, restore.yml)
```

## Key Technical Decisions

1. **Same stack, clean rebuild**: No technology changes — SvelteKit, Supabase, Rust/WASM are
   proven for this use case. The rebuild focuses on architectural cleanliness.

2. **Client-side encryption invariant**: ALL cryptographic operations happen in the browser
   via the Rust WASM module. The server stores only ciphertext and encrypted keys.
   Never transmit plaintext content or unencrypted secret keys.

3. **No hardcoded pepper in production**: The previous codebase embedded a pepper value
   directly in Rust source. DMVault should use environment-based or per-user pepper/salt
   strategies to avoid a single point of compromise.

4. **RLS-first database design**: Every table gets RLS policies at creation time.
   The previous project required iterative migration fixes for service-role permissions —
   DMVault designs these correctly upfront.

5. **Two-tier auth in hooks**: Fast local JWT check for route guarding (no network call),
   lazy verified `getUser()` call only when needed. MFA/AAL2 enforced at the hook level.

6. **Route grouping by audience**: `(admin)` for staff, `(landing)` for public.
   No `(client)` group — DMVault is employee-only. Components mirror this structure.

7. **Root account via marker, not role** (designed 2026-09-17, `memory-bank/rootAccount.md`):
   the break-glass governance authority is an ordinary System Admin login carrying a
   `private.root_accounts` marker (singleton index, RLS SELECT self-only, immutability
   triggers). Root's extra power is a target-based exception in the existing
   user-governance actions — System Admins cannot demote, archive, or delete other System
   Admins (D9); Root alone can — no fork of `private.has_permission()` and no new broadcast
   role.
