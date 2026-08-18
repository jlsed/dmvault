# DMVault — Product Context

## Why This Project Exists

DMV IP Consultancy manages sensitive intellectual property documents for clients — patent filings,
trademark applications, legal correspondence, and proprietary business documents. These files
require the highest level of confidentiality. The company needs a platform that:

1. **Guarantees client confidentiality** through zero-knowledge encryption — the server
   never has access to plaintext file contents
2. **Streamlines operations** with a unified back-office for managing clients, applications,
   invoices, and reports
3. **Enforces security architecturally** — encryption is built into the system, not just
   policy-based

## Problems It Solves

| Problem                                           | Solution                                                     |
| ------------------------------------------------- | ------------------------------------------------------------ |
| Sensitive IP documents at risk in transit/at rest | Client-side AES-256-GCM encryption before upload             |
| Server breach exposes all client data             | Zero-knowledge architecture — server only stores ciphertext  |
| Staff needs to manage many clients/applications   | Admin back-office with role-based access                     |
| Regulatory/audit compliance                       | Append-only audit log for all operations                     |
| Password loss = permanent data loss               | Recovery key mechanism with separate KEK wrapping            |
| Secure file sharing between parties               | Hybrid X25519 ECDH encryption with per-recipient DEK entries |

## User Personas

### Admin / Staff

- Manages client accounts, IP applications, invoicing
- Uploads and organizes encrypted files on behalf of clients
- Views audit logs and system health
- Generates reports and exports
- Manages own encryption keys (master key + recovery key)

DMVault is **employee-only** — there is no client-facing portal. All interactions are
performed by DMV IP Consultancy staff on behalf of their clients.

### Clients (Domain Entities)

Clients are individual inventors or organizations who engage DMV IP Consultancy to register and patent their ideas, innovations, or trademarks on their behalf. Instead of clients navigating complex legal paperwork, filing procedures, and office actions themselves, DMV IP Consultancy manages all administrative, filing, and document processing workflows for them.

## User Experience Goals

1. **Security without friction** — Encryption is transparent to the user; they just upload
   and download files normally
2. **Professional, trustworthy UI** — Clean shadcn-svelte design appropriate for a legal/IP
   consultancy
3. **Responsive** — Works on desktop and mobile
4. **Accessible** — WCAG 2.2 AA compliance
5. **Fast** — Client-side filtering, optimistic UI updates, minimal server round-trips

DMVault addresses critical security challenges faced by intellectual property consultancies.  Sensitive IP assets such as trade secrets and trademark filings are at risk of data leaks during storing in cloud storages, so with the help of cryptography we aim to protect clients data through encryption algorithms