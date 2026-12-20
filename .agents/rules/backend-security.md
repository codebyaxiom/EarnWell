---
paths:
  - "backend/**"
  - "server/**"
  - "api/**"
  - "src/api/**"
---

# 🛡️ Backend Security, Architecture & Data Access Standards

> This rule automatically activates ONLY when an AI agent reads or modifies backend, server, or API files.

---

## 1. The 7 Doors of AppSec (Zero-Trust Invariants)
1. **Never Leak Keys:** Private API keys, database credentials, and service role keys must never be exposed to the client or public endpoints.
2. **BOLA / IDOR Defense:** Verify that the authenticated session owns the record being accessed (`req.user.id === record.owner_id`). Never trust a user-supplied ID in `req.body`.
3. **Database RLS:** Ensure all Supabase/PostgreSQL tables enforce Row Level Security locked to `auth.uid() = user_id`.
4. **Mass Assignment Defense:** Pass request bodies through strict schema validation (Zod/Joi with `stripUnknown: true`). Never pass raw `req.body` directly into database inserts or updates.
5. **Authoritative State:** Financial balances, transactions, and academic grades must be calculated server-side from database truths.
6. **Rate Limiting:** Protect authentication, password reset, and expensive AI routes with **per-client partitioned** Fixed Window or Token Bucket limiters (`userId`/API key/IP with `rate` + `burst`, never one global bucket) returning HTTP 429.
7. **Debug Quarantine:** Ensure all test/debug endpoints and live `.env` files are blocked in production.
8. **Password Storage:** Hash passwords with **Argon2id** or **bcrypt** (cost `10-12`, per-user salt) and verify via constant-time compare; never use two-way encryption or raw MD5/SHA-256.

---

## 2. Dependency Inversion Principle (DIP)
* High-level business logic must depend on abstractions (repository interfaces and adapters), not direct database driver instantiations.
* Database operations must support running fast local unit tests on SQLite while deploying cleanly to Supabase PostgreSQL in production without modifying business controllers.
* AI inference must standardize on the OmniRoute OpenAI-compatible gateway (`http://localhost:20128/v1`).

---

## 3. YAGNI Discipline
* Do not add speculative database columns ("baka kailanganin next year").
* Build only what the active living specification requires.

---

## 4. Observability & Telemetry Standard
* Every backend service must implement `GET /api/system/health` returning JSON: `{ status: "healthy", uptime, db_read_ms, db_write_ms, memory }`.
* Pin all server timestamps explicitly to `Asia/Manila (UTC+8)`.

---

## 5. Transactional Email & Notification Invariants
* **DNS Deliverability Triad:** Production email domains must enforce SPF (`v=spf1 ... ~all`), DKIM (`selector._domainkey`), and DMARC (`p=quarantine` or `p=reject`).
* **Subdomain Isolation:** Send transactional messages (auth, receipts, OTPs) from dedicated subdomains (e.g. `auth.domain.com` or `mail.domain.com`), keeping them isolated from marketing traffic.
* **Sandbox Prohibition:** Never deploy shared vendor test senders (e.g. `onboarding@resend.dev` or `noreply@supabase.co`) in production.
* **Mailbomb Defense:** Protect all public email-triggering routes (password resets, OTP resends) with strict IP/email rate limits (max 3 per 15 min) and generic response status to block user enumeration.

---

## 6. VPS, Docker & Firewall Hardening Invariants
*Reference: `D:\Axiom_Vault\03 Resources\VPS Exposure & Docker-UFW Server Hardening Guide.md`*
* **UFW Default-Deny:** Enable `ufw default deny incoming` and permit only required ports (`22`, `80`, `443`) so closed ports silently drop packets instead of leaking host liveness via TCP `RST`.
* **Docker Port-Binding Quarantine:** Never expose internal containers via bare `-p 8080:80` (Docker `iptables` rules bypass UFW). Always bind internal ports to localhost (`127.0.0.1:8080:80`) behind a reverse proxy or restrict `DOCKER-USER`.
* **Web-Root `.env` & SSH Hygiene:** Keep `.env` files outside web-served directories (`public/`, `static/`, `dist/`, `www/`), disable SSH password auth in favor of keys, and expect Certificate Transparency (`crt.sh`) bots to probe newly issued domains within seconds.
