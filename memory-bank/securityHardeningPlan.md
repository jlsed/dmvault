# DMVault - Security Hardening Implementation Plan

**Status:** Workstream A (in-memory rate limiter) shipped 2026-10-23; Workstreams B and C not started.
**Date:** 2026-10-23.
**Scope:** three workstreams split for parallel execution:

1. In-memory rate limiter.
2. Rust crypto unit tests.
3. WASM hardening.

**Out of scope for this plan:** CSP/security headers (separate workstream), leaked-password
protection (deferred), Playwright E2E, CI workflow. This plan only covers the three gaps above.

## Ground rules

- Every task ships with its tests in the same change. No test debt.
- No production behavior change beyond the items listed here.
- WASM changes require rebuilding `src/lib/pkg` with `npm run build:wasm` and committing the
  generated artifact. Never hand-edit `src/lib/pkg`.
- Run `npm run check`, `npm run lint`, `npm run test:unit -- --run`, and `npm run test:rust`
  before calling a workstream done.
- Read `memory-bank/systemPatterns.md` before touching `hooks.server.ts` or the WASM boundary.
- Follow the existing code style: tabs, single quotes, no comments unless the logic is subtle.

## Current constraints discovered during planning

These shape the tasks below.

- The app runs on Vercel serverless. An in-memory limiter is per-instance and resets on cold
  start. The DB-persisted login lockout (`private.login_attempts` +
  `api.pre_check_login_lockout` / `api.process_failed_login`) stays the authoritative
  credential-stuffing defense. The new limiter is a supplementary flood gate.
- `hooks.server.ts` already creates the Supabase server client and calls
  `supabase.auth.getSession()` for the route guard. The limiter can reuse that local session to
  key authenticated requests by user id instead of IP, which avoids one office NAT exhausting
  the whole team's budget.
- `rust/src/lib.rs` currently embeds the Argon2 pepper with `option_env!("DMVAULT_PEPPER")`.
  This means the pepper ships inside the public WASM. That is a separate, versioned migration
  problem and is not fixed here. See "Residual findings".
- Several Rust entry points take or return `JsValue`, which cannot run under native
  `cargo test`. They need thin wrapper / pure-core splits before unit tests can cover them.
- `src/lib/pkg/rust.d.ts` currently exports raw-key functions:
  `decrypt_private_key` (and its `DecryptedPrivateKey` getters) and
  `master_key_bytes_to_hex`. Neither is used by app code. Both contradict the zero-knowledge
  rule in `memory-bank/securityAudit.md` item 22.

## Verification commands

```bash
npm run check
npm run lint
npm run test:unit -- --run
npm run test:rust
npm run build:wasm
```

Manual smoke after the WASM changes: upload a file, open it, verify integrity, change the
master password, then lock and unlock the vault.

---

# Workstream A - In-memory rate limiter

## Goal

Reject request floods at the SvelteKit hook boundary without adding a database table, a
dependency, or an external service. Return standard rate-limit headers and a 429 with
`Retry-After`.

## Known limitation

The store is per serverless instance. It does not coordinate across Vercel instances and resets
on cold start. Document this in the module header and in `memory-bank/activeContext.md`. The
module interface must allow a future DB or Redis store to replace the Map without changing the
hook.

## Design

- **Algorithm:** token bucket. Capacity = `limit`, refill rate = `limit / windowMs`. This
  smooths bursts without a sliding-window log. One bucket per `bucket:subject` key.
- **Store:** module-level `Map<string, { tokens: number; updatedAt: number }>`.
- **Keying:** authenticated request -> `user:<uuid>`; otherwise `ip:<normalized address>`.
  Normalize `::1` to `127.0.0.1`, matching the existing route actions.
- **Buckets and policies** (first match wins):

  | Bucket | Match | Limit | Window |
  | --- | --- | --- | --- |
  | `auth` | `/login`, `/forgot-password`, `/reset-password`, `/setup`, `/auth/` | 60 | 10 min |
  | `api` | path starts with `/api/` | 120 | 1 min |
  | `mutation` | method not GET/HEAD/OPTIONS | 60 | 1 min |
  | `page` | every other GET | 600 | 1 min |

  The auth limit is deliberately generous. Employees may share one office IP, and the DB
  lockout already handles per-email credential attempts. Do not lower it to a handful without
  checking the office NAT assumption.
- **Skips:** `/_app`, `/favicon.ico`, `/robots.txt`, requests whose pathname ends in a static
  file extension, `/api/cron/*`, `OPTIONS`, `HEAD`.
- **Headers on every limited response:**
  `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset` (epoch seconds when the
  bucket is full again), and on 429 `Retry-After` (seconds until one token is available).
- **429 body:** JSON `{ "error": "Too many requests" }` for `/api/*` or JSON `Accept`; plain
  text otherwise. Add `Cache-Control: no-store`.
- **Failure mode:** any unexpected error is caught and the request is allowed (fail open). Log
  at most once per minute to avoid log spam.
- **Memory safety:** hard cap of 10,000 keys. On insert at the cap, delete expired entries
  first, then the oldest insertion-order key. Run a lazy sweep every 256 consumes.
- **Testability:** inject the clock (`now: () => number`, default `Date.now`) and expose
  `resetRateLimiter()` for tests and HMR.

## Tasks

### A1 - Add the limiter service

Files: `src/lib/server/services/rate-limit.ts` (new).

- Define `RateLimitPolicy`, `RateLimitDecision`, `resolveRateLimitPolicy(pathname, method)`.
- Implement `consumeRateLimit(bucket, subject, policy, now?)` returning
  `{ allowed, limit, remaining, retryAfterSeconds, resetAtSeconds }`.
- Implement `buildRateLimitHeaders(decision)` and `rateLimitResponse(pathname, decision)`.
- Implement `resetRateLimiter()`.
- Add the per-instance limitation to the module JSDoc.

Done when: unit tests in A2 pass and the module imports cleanly in the Vitest server project.

### A2 - Unit-test the limiter service

Files: `src/lib/server/services/rate-limit.test.ts` (new).

Cover:

- policy mapping for each bucket plus the skip list.
- allow below capacity, deny at capacity, refill after time passes.
- burst behavior (capacity consumed then steady refill).
- key isolation (`user:a` does not affect `user:b`, `ip` separate from `user`).
- `resetRateLimiter()`.
- map cap and eviction at 10,000 keys.
- header values and `Retry-After` rounding.
- invalid/absent clock values fail safe.

Use a fake clock, not `vi.useFakeTimers`, so the tests do not depend on timer globals. Assert
with `expect` on numbers, not snapshots.

### A3 - Wire the limiter into `hooks.server.ts`

Files: `src/hooks.server.ts`.

- Keep the existing `_app` / favicon short-circuit.
- Add the static-extension and cron skips.
- Create the Supabase client, then call `supabase.auth.getSession()` once and reuse the result
  for the existing route guard. Do not add a second `getSession` call.
- Normalize the client address. Wrap `getClientAddress()` in try/catch; if it fails, use
  `unknown` as the subject.
- Resolve the policy, consume, and return the 429 response before any account-status lookup or
  MFA check.
- Leave all existing redirect and archived-account behavior unchanged.

Done when: existing `hooks.server.test.ts` cases still pass with a default-allow mock.

### A4 - Extend `hooks.server.test.ts`

Files: `src/hooks.server.test.ts`.

- Add `getClientAddress: () => '127.0.0.1'` to the event factory.
- Mock `$lib/server/services/rate-limit` in `beforeEach` with an allow-all default.
- Add cases: denied request returns 429 with `Retry-After` and `resolve` is not called;
  `/_app` and `/api/cron/*` bypass the limiter; authenticated request is keyed by user id;
  unauthenticated request is keyed by IP; limiter internal failure allows the request.
- Keep the seven archived-account cases green.

### A5 - Document the limitation

Files: `memory-bank/systemPatterns.md`, `memory-bank/activeContext.md`.

- Add a short "Rate limiting" subsection under Authentication/Session Management: token
  bucket, per-instance caveat, policies, fail-open, and the DB lockout as the authoritative
  login defense.
- Add the workstream to active context once implemented, not before.

## Acceptance criteria

- No database migration and no new dependency.
- `npm run test:unit -- --run` green, including the new service and hook cases.
- `npm run check` and `npm run lint` clean on touched files.
- A manual burst against `/api/ping` returns 429 after the configured limit and recovers after
  the refill window.
- Normal page navigation and form submissions are unaffected.

## Risks

- **False positives behind NAT.** Mitigated by user-id keying for sessions and the generous
  auth limit.
- **Cold-start reset.** Accepted. Do not market this as a global rate limiter in the defense
  write-up. Call it a per-instance flood gate.
- **Hook ordering regression.** The `getSession` move must not add a network call or change the
  archived-account redirect order. Review the diff against `memory-bank/systemPatterns.md`.

---

# Workstream B - Rust crypto unit tests

## Goal

Add native `cargo test` coverage for every crypto module: KEK derivation, master key wrapping
and recovery, file encryption and decryption, re-sharing, block signatures, and the vault
lifecycle. This is the security core; it currently has zero Rust tests.

## Prerequisites

Workstream C should land first because it splits the `JsValue` entry points into pure cores.
If B starts before C, limit B to modules that are already native-safe:

- `lib.rs` hex and SHA-256 helpers.
- `block_signature.rs`.
- `masterkey_generator.rs` and `masterkey_decryptor.rs` (they already return Rust structs).

Leave `vault.rs`, `decrypt_file.rs`, `encrypt_file.rs` multi/re-share, and any `JsValue`
entry point to B after C.

## Test harness

### B1 - Add the Rust test runner

Files: `scripts/test-rust.mjs` (new), `package.json`.

- Load `.env` with `dotenv`.
- Default `DMVAULT_PEPPER` to `dmvault-unit-test-pepper` only when unset. Print a notice so it
  is clear the shipped WASM is not being built with that value.
- Spawn `cargo test` in `rust/` with `stdio: 'inherit'` and propagate the exit code.
- Add `"test:rust": "node scripts/test-rust.mjs"` to `package.json`.

Why a script: `get_key_encryption_key` reads `option_env!("DMVAULT_PEPPER")` at compile time.
Running `cargo test` directly without the variable produces a binary whose KEK calls return
`Err`. The script makes the suite runnable on a clean machine and in CI.

Done when: `npm run test:rust` runs and exits 0 on the current suite (initially zero tests is
fine if the script is added before the suites).

### B2 - Extract the pepper-injectable KEK helper

Files: `rust/src/lib.rs`.

- Add `pub(crate) fn derive_kek_with_pepper(input: &str, salt: &str, pepper: &[u8]) -> Result<Vec<u8>, String>`.
- Make `get_key_encryption_key` call it with `get_pepper()?`.
- Keep the Argon2 parameters unchanged: `m=65536`, `t=3`, `p=1`, output 32 bytes.
- Zeroize `input_with_pepper` inside the helper.

Done when: existing WASM build still succeeds and the helper is callable from tests with a
fixed pepper.

## Test matrix

Add `#[cfg(test)] mod tests` at the bottom of each module. Colocated tests can read private
fields; integration tests in `rust/tests/` should use only public getters. Prefer colocated
tests for this suite.

### B3 - `lib.rs`

- `hex_to_bytes` round-trips `bytes_to_hex`.
- `hex_to_bytes` rejects odd length and non-hex characters with the documented messages.
- `hash_file(b"abc")` equals
  `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`.
- `hash_file(b"")` equals the SHA-256 empty-string vector.
- `generate_nonce()` returns 12 bytes and two calls differ.
- `derive_kek_with_pepper` is deterministic for the same input, salt, pepper.
- Changing the password, salt, or pepper changes the 32-byte output.
- The output length is exactly 32.

### B4 - `masterkey_generator.rs`

- `encrypt_master_key` returns a 32-byte public key, a 48-byte encrypted private key
  (32 + 16 tag), a 12-byte nonce, and a non-empty salt.
- Decrypting with the same password returns the original 32-byte private key.
- A wrong password fails.
- A flipped ciphertext byte fails.
- A nonce of the wrong length fails.
- `encrypt_master_key_with_recovery` returns a 64-character hex recovery key.
- The password wrap and recovery wrap decrypt to the same private key.
- Password and recovery salts and nonces are independent.
- A wrong recovery key fails.

### B5 - `masterkey_decryptor.rs`

- `decrypt_private_key` succeeds with the correct password and returns 32 bytes.
- Wrong password, wrong salt, wrong nonce length, and wrong ciphertext length return
  `success = false` with an error string, never a panic.
- `re_encrypt_private_key` produces a payload that decrypts with the new password.
- The old password fails after re-encryption.
- `recover_and_reencrypt_private_key` produces a new password wrap and a new recovery wrap.
- The new password and the new recovery key both decrypt to the original private key.
- The old recovery key and old password fail.
- `generate_recovery_key_for_existing` works with the current password and fails with the
  wrong password.

### B6 - `encrypt_file.rs` and `decrypt_file.rs`

- Single-recipient round trip: encrypt with the recipient public key, build a
  `DecryptionContext`, decrypt, compare plaintext and `original_hash_hex`.
- Empty file, 1-byte file, and 1 MiB pseudo-random file.
- Ciphertext differs from plaintext and the original hash is correct.
- Wrong recipient cannot decrypt.
- Flipped ciphertext byte fails the AES-GCM tag.
- Flipped ephemeral public key fails.
- Wrong nonce lengths fail validation with `success = false`.
- Invalid recipient public key length returns the documented error.
- Multi-recipient: every recipient decrypts, a non-recipient fails, DEK entry count matches,
  each entry has the expected hex lengths.
- Empty recipient list returns an error.
- Re-share: original recipient still decrypts, new recipient decrypts, non-recipient fails,
  wrong sharer password fails.
- Revision flow in the vault: encrypt a new version with the existing DEK, then decrypt it as
  a holder.

### B7 - `block_signature.rs`

- Fixed input produces the pinned SHA-256 vector (compute once, hardcode, include a comment
  with the exact input string).
- Empty `previous_block_hash` and `"0"` produce the same signature.
- Empty uploader id and empty file hash return `success = false` with the exact messages.
- Fractional `timestamp_ms` is truncated the same way in both calls.

### B8 - `vault.rs`

- Fresh state: `is_vault_unlocked()` is false.
- `unlock_vault` with the correct password returns success and sets unlocked.
- `unlock_vault` with the wrong password returns failure and leaves the vault locked.
- `lock_vault` clears the key and `is_vault_unlocked()` becomes false.
- `decrypt_file_in_vault` succeeds after unlock and fails while locked with the uniform
  "Vault is locked" error.
- `encrypt_file_in_vault` revision flow succeeds after unlock and fails while locked.
- `re_encrypt_dek_in_vault` succeeds after unlock and fails while locked.
- A second unlock replaces the key, and the previous key no longer decrypts.
- Call `lock_vault()` at the start and end of each test. `thread_local` state is per test
  thread, but the explicit reset keeps failures from leaking into other cases.

## Acceptance criteria

- `npm run test:rust` green.
- No changes to production crypto behavior. The only runtime change is the thin wrapper
  split from Workstream C.
- `npm run build:wasm` still succeeds and the generated package still compiles with
  `npm run check`.
- Every public crypto entry point has at least one success and one failure test.

## Risks

- **Argon2 cost.** Each KEK derivation is 64 MB and 3 iterations. Keep the number of
  derivations bounded; do not add property tests that call it hundreds of times.
- **`JsValue` on native.** Do not call entry points that take or return `JsValue` from native
  tests. Use the pure cores from Workstream C.
- **Thread-local vault.** Tests may share a test thread. Always reset with `lock_vault()`.
- **Test pepper.** The compiled-in pepper must be stable for a test run. Use
  `npm run test:rust`; do not run bare `cargo test` and assume it picked up `.env`.

---

# Workstream C - WASM hardening

## Goal

Shrink the public WASM API to the functions the app actually uses, remove every path that
hands raw key material to JavaScript, and make the crypto core testable without weakening the
vault boundary.

## Findings driving this work

1. `rust/src/masterkey_decryptor.rs` exports `decrypt_private_key` and a
   `DecryptedPrivateKey` class with `private_key()` and `private_key_hex()` getters. App code
   never calls them. Any script running in the page can call them with a password and receive
   raw X25519 private key bytes. This violates `memory-bank/securityAudit.md` item 22.
2. `rust/src/lib.rs` exports `master_key_bytes_to_hex`, which returns the derived KEK as hex.
   App code never calls it. Same violation.
3. `rust/src/decrypt_file.rs` exports a password-based `decrypt_file(JsValue)` wrapper. App
   code uses `decrypt_file_in_vault` instead. The wrapper is dead and gives another
   password-to-plaintext path.
4. `rust/src/encrypt_file.rs` exports `re_encrypt_dek_for_recipient(JsValue)`. App code uses
   `re_encrypt_dek_in_vault` instead. The wrapper is dead.
5. The `JsValue` entry points block native unit tests. Splitting them into thin wrappers plus
   pure cores fixes testability and makes the export surface explicit.

## Tasks

### C1 - Split `lib.rs`

Files: `rust/src/lib.rs`.

- Add `derive_kek_with_pepper` (shared with B2).
- Remove `master_key_bytes_to_hex` entirely. It has no caller.
- Keep `hash_file`, `generate_nonce_hex`, and the hex helpers. They do not expose secrets.

Done when: `rg master_key_bytes_to_hex` returns no hits under `rust/src` or `src/`.

### C2 - Make the master-key decrypt path internal

Files: `rust/src/masterkey_decryptor.rs`.

- Change `decrypt_private_key` from `#[wasm_bindgen] pub fn` to `pub(crate) fn`.
- Remove `#[wasm_bindgen]` from `DecryptedPrivateKey` and its getter impl, or delete the
  struct if only the internal function uses it. Keep the fields accessible to the internal
  caller.
- Do not change the AES-GCM or Argon2 logic.
- Keep `re_encrypt_private_key`, `recover_and_reencrypt_private_key`, and
  `generate_recovery_key_for_existing` exported. They return encrypted material only.

Done when: the generated `rust.d.ts` no longer declares `decrypt_private_key` or
`DecryptedPrivateKey`, and `vault.rs` still compiles.

### C3 - Extract the vault pure cores

Files: `rust/src/vault.rs`.

- `unlock_vault`: keep the `#[wasm_bindgen]` wrapper for JS. Move the logic into
  `pub(crate) fn unlock_vault_impl(...) -> VaultStatusResult`. The wrapper serializes the
  result with `serde_wasm_bindgen`.
- `decrypt_file_in_vault`: keep the wrapper, add
  `pub(crate) fn decrypt_file_in_vault_impl(input: &VaultDecryptInput) -> DecryptedFileResult`.
- `encrypt_file_in_vault`: keep the wrapper, add
  `pub(crate) fn encrypt_file_in_vault_impl(input: &VaultEncryptInput) -> VaultEncryptResult`.
- `re_encrypt_dek_in_vault`: keep the wrapper, add
  `pub(crate) fn re_encrypt_dek_in_vault_impl(input: &VaultReShareInput) -> VaultReShareResult`.
- Keep `lock_vault` and `is_vault_unlocked` as they are.
- Do not change key handling, zeroization, or error strings.

Done when: JS-visible signatures are unchanged for the kept functions and native tests can
call the `_impl` functions.

### C4 - Extract the file pure cores

Files: `rust/src/encrypt_file.rs`, `rust/src/decrypt_file.rs`.

- `encrypt_file`: already native-safe. Keep the export for tests and potential single-file use.
- `encrypt_file_multi`: keep the wrapper, add
  `pub(crate) fn encrypt_file_multi_inner(file_data: &[u8], recipients: &[RecipientInput]) -> MultiKeyEncryptResultData`.
- `decrypt_file`: remove the `#[wasm_bindgen]` wrapper. Keep `DecryptionContext`,
  `DecryptedFileResult`, and the internal logic as
  `pub(crate) fn decrypt_file_with_context(context: &DecryptionContext) -> DecryptedFileResult`
  only if `vault.rs` or the tests need it. If `rg` confirms zero callers after the wrapper is
  removed, delete the dead function and keep the shared result struct.
- `re_encrypt_dek_for_recipient`: remove the `#[wasm_bindgen]` wrapper. Keep the inner logic
  only if `vault.rs` reuses it or B6 tests it. Otherwise delete the function and its input
  structs.

Done when: `rg` shows no app imports for the removed exports and the WASM build succeeds.

### C5 - Rebuild and inspect the artifact

Files: `src/lib/pkg/*` (generated), `rust/target/*` (ignored).

- Run `npm run build:wasm`.
- Verify `src/lib/pkg/rust.d.ts` no longer declares `decrypt_private_key`,
  `DecryptedPrivateKey`, `master_key_bytes_to_hex`, `decrypt_file`, or
  `re_encrypt_dek_for_recipient`.
- Verify the kept functions still appear: `unlock_vault`, `lock_vault`,
  `is_vault_unlocked`, `decrypt_file_in_vault`, `encrypt_file_in_vault`,
  `re_encrypt_dek_in_vault`, `encrypt_file`, `encrypt_file_multi`, `hash_file`,
  `generate_block_signature`, `re_encrypt_private_key`,
  `recover_and_reencrypt_private_key`, `generate_recovery_key_for_existing`.
- Run `npm run check` and the full unit suite.

Done when: artifact diff contains only the intended export removals and the wrapper
refactors.

### C6 - Add the export-surface regression test

Files: `src/lib/features/files/crypto/wasm-boundary.test.ts` (new), `vite.config.ts`.

- Add a browser test that imports `$lib/pkg/rust` and asserts the removed functions are not
  properties of the module.
- Assert the kept vault functions exist.
- Run one round trip through the real artifact: `encrypt_master_key_with_recovery`, then
  `unlock_vault`, then `is_vault_unlocked`, then `lock_vault`.
- Add the test file to the `client` Vitest project include list (the current include only
  matches `*.svelte.test.ts`). Keep the new pattern narrow, for example
  `src/lib/features/files/crypto/**/*.boundary.test.ts`.

Done when: the test fails if a removed export comes back.

### C7 - Document the residual findings

Files: `memory-bank/securityAudit.md`, `memory-bank/techContext.md`.

Record these as known and not fixed in this workstream:

- **Pepper embedded in WASM.** `option_env!("DMVAULT_PEPPER")` embeds the pepper in the public
  binary. The audit rule says the pepper must be a server secret passed as a parameter. Fixing
  this requires either server-side KDF (breaks zero-knowledge), a per-session pepper endpoint
  (the client still sees it), or a versioned KDF + re-wrap migration for every user. Do not
  change the derivation without a migration plan.
- **Raw ECDH shared secret used as the AES key.** `hkdf` is a dependency but unused. Changing
  this requires a ciphertext version marker and dual-read support. Keep the current behavior
  pinned by tests until a migration is designed.
- **Group size and key rotation.** No key rotation or DEK expiry exists. Out of scope.

## Acceptance criteria

- No raw private key or KEK ever crosses into JavaScript. Verified by code review, the
  generated `rust.d.ts`, and C6.
- The only decrypt paths exposed to JS are vault-based.
- `npm run build:wasm`, `npm run check`, `npm run test:unit -- --run`, and
  `npm run test:rust` all pass.
- Manual smoke: upload, open, verify integrity, share, re-share, change password, lock and
  unlock.

## Risks

- **Removing exports is a breaking API change.** `rg` confirms no app callers. Any external
  consumer would break; there is none in this repo. Call it out in the commit message.
- **Artifact drift.** The generated package is committed. If WASM is not rebuilt, the old
  exports remain and the hardening is cosmetic. C5 and C6 are the guardrail.
- **Test/refactor overlap with Workstream B.** Both touch the same Rust files. Land C first,
  then B on top. Do not run both in parallel on the same branch.

---

# Split and sequencing

| Order | Workstream | Tasks | Depends on | Can run in parallel with | Estimate |
| --- | --- | --- | --- | --- | --- |
| 1 | A - Rate limiter | A1-A5 | none | C | 1 day |
| 2 | C - WASM hardening | C1-C7 | none | A | 1 day |
| 3 | B - Rust tests | B1-B8 | C1-C4 (for boundary tests) | A | 1.5 days |
| 4 | Verification | all | A, B, C | none | 0.5 day |

Recommended split for two engineers:

- Engineer 1 owns Workstream A end to end (service, hook wiring, tests, docs).
- Engineer 2 owns Workstream C, then Workstream B on the same branch.
- Engineer 2 can start B3-B5 (lib, masterkey generator, masterkey decryptor, block signature)
  while C is in review, because those modules are already native-safe or only need B2.
- Reviewer checks the hook ordering in A and the export diff in C. Those are the two places
  where a subtle regression would hide.

Branch plan:

- `security/rate-limit` for A.
- `security/wasm-hardening` for C.
- `test/rust-crypto` for B, branched after C merges or stacked on C.
- Merge A independently. Merge C before B.

# Definition of done

- Rate limiter: 429 behavior verified, headers verified, per-instance limitation documented,
  unit and hook tests green.
- Rust tests: every crypto module has success and failure cases, `npm run test:rust` is part
  of the routine checks, and the script is documented.
- WASM hardening: removed exports absent from the generated typings, vault boundary unchanged,
  regression test in place, residual findings written into the security audit.
- No new dependencies, no database migrations, no CSP changes, no leaked-password work.
