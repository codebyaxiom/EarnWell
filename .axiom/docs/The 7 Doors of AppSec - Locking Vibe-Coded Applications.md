---
type: resource-guide
category: security
applies_to: [web, backend, mobile, ai-python]
when_to_read: "When implementing auth, database queries, RLS, validation, or rate limiting"
title: The 7 Doors of AppSec  -  Locking Vibe-Coded Applications
created: 2026-11-21
updated: 2026-12-20
tags:
  - security
  - appsec
  - vibe-coding
  - zero-trust
  - rls
  - bola
  - audit
---

# 🚪 The 7 Doors of AppSec: Locking Vibe-Coded Applications

> **Core Philosophy:** AI coding assistants (Cursor, Claude Code, Antigravity) are exceptional at generating functional user interfaces and happy-path database queries, but they naturally default to trusting client input. Attackers using browser developer tools (`F12`) do not need complex exploits to compromise a vibe-coded system. They simply exploit one of 7 predictable open doors.

---

## 🗺️ The 60-Second Attack Surface Map

```mermaid
flowchart TD
    Attacker["Attacker with DevTools (F12)"] --> Door1["1. Client Bundle Secrets (15s)\nExtracts sk_live, API keys in VITE_"]
    Attacker --> Door2["2. BOLA / IDOR (30s)\nChanges /api/user/104 to 103"]
    Attacker --> Door3["3. Naked Database RLS (35s)\nDumps tables via public anon key"]
    Attacker --> Door4["4. Mass Assignment (45s)\nInjects role: 'admin' into JSON payload"]
    Attacker --> Door5["5. Client Price Tampering (50s)\nSends price: 0.01 in checkout request"]
    Attacker --> Door6["6. Unthrottled AI Endpoints (55s)\nSpams routes, exhausting cloud quotas"]
    Attacker --> Door7["7. Debug Endpoints & Git Leaks (60s)\nProbes /api/debug or public .env"]
```

---

## 🛡️ Deep Dive: The 7 Doors & Mandatory Defensive Invariants

### 1. Door 1: Secret Keys Leaked in Client Bundles (15 Seconds)
* **The Flaw:** When instructed to connect third-party APIs (OpenAI, Gemini, Stripe, Resend), AI coding tools frequently place secret keys in `.env` files prefixed with `VITE_` or `NEXT_PUBLIC_` so components work immediately without configuring a backend server route.
* **The Exploit:** An attacker opens browser DevTools -> Sources -> searches the minified bundle for `sk_`, `key`, or `live_`.
* **The Defensive Invariant:**
  * Client bundles must never contain private keys.
  * All paid API calls (LLMs, SMS, payment checkouts) must reside behind backend proxy endpoints.
  * Vite and Next.js public variables are restricted exclusively to non-sensitive identifiers (e.g. Supabase project URL, Supabase public `anon` key).

### 2. Door 2: Broken Object Level Authorization / BOLA (30 Seconds)
* **The Flaw:** AI generates route handlers that check if a user is logged in (Authentication), but fails to verify if that specific user owns the record being requested or modified (Authorization).
* **The Exploit:** User 104 logs in, inspects network traffic, and changes `/api/projects/104` to `/api/projects/103` in fetch calls, reading or deleting another student's or customer's private records.
* **The Defensive Invariant:**
  * Never trust `userId` or `ownerId` sent inside `req.body` or query parameters.
  * Always cross-reference the requested record ID against the authenticated session token (`req.user.id`).
  * Return HTTP 403 or 404 whenever a session attempts to read or mutate unowned records.

### 3. Door 3: Naked Database Connections (Supabase & Firebase RLS)
* **The Flaw:** Applications connecting directly from the browser to Supabase or Firebase rely on the public `anon` key. If Row Level Security (RLS) is disabled or set to permissive defaults (`USING (true)`), the public key permits unrestricted read/write access.
* **The Exploit:** Attacker opens browser console and runs `supabase.from('users').select('*')` to download the entire customer or student database.
* **The Defensive Invariant:**
  * RLS is non-negotiable on 100% of tables.
  * Policies must be strictly locked to authenticated user context: `CREATE POLICY "User Data Access" ON table_name FOR ALL USING (auth.uid() = user_id)`.
  * The `anon` key is designed to be public. RLS policies are the only lock.

### 4. Door 4: Mass Assignment Vulnerability (45 Seconds)
* **The Flaw:** Backend routes take `req.body` directly and pass it straight into database update methods (e.g. `Model.update(req.body)` or `db.query("UPDATE users SET ? WHERE id = ?", [req.body, id])`).
* **The Exploit:** Attacker sends an update profile request appending `{ "role": "admin", "is_verified": true, "balance": 999999 }`. The unvalidated fields overwrite database columns.
* **The Defensive Invariant:**
  * Strict schema whitelisting is mandatory across all mutation endpoints (using Zod or Joi).
  * Use `.strict()` or `stripUnknown: true` to strip or reject any payload property not explicitly defined in the schema.
  * Server-set fields (`role`, `is_admin`, `balance`, `created_at`) must never be writable via client payloads.

### 5. Door 5: Client-Side Price & Authority Tampering (50 Seconds)
* **The Flaw:** An application allows the frontend to compute totals or submit transaction amounts (e.g. `{ item_id: 4, amount: 10 }`).
* **The Exploit:** Attacker modifies the network payload in DevTools or Postman to `{ item_id: 4, amount: 0.01 }` to purchase high-value services for pennies.
* **The Defensive Invariant:**
  * The frontend client only expresses intent (`item_id` and `quantity`).
  * The backend retrieves authoritative item prices, computes totals, applies discounts, and processes payments server-side.
  * Payment webhooks must always verify provider HMAC signatures (PayMongo, Stripe, GCash) before crediting accounts.

### 6. Door 6: Unthrottled API & AI Endpoints (55 Seconds)
* **The Flaw:** Endpoints that trigger expensive cloud operations (LLM text synthesis, OCR, image uploads, SMS OTP generation) are left unprotected by rate limiters.
* **The Exploit:** A bot fires 500 requests per minute against an AI route, exhausting monthly API budgets or knocking the server offline.
* **The Defensive Invariant:**
  * Apply Fixed Window or Token Bucket rate limiters (`express-rate-limit`, `rate-limiter-flexible`) to authentication, password reset, and AI routes.
  * Key rate limits by `userId` (or client IP with `trust proxy` enabled behind Vercel/Cloudflare).
  * **Per-Client Buckets Only (`thachdv.it`):** Never share a single global rate-limit bucket across all users (one bot drains every token and triggers `429` for legitimate users). Partition buckets per client (IP, API key, or `userId`) with explicit `rate` and `burst` limits.
  * Return standard HTTP 429 ("Too Many Requests") with informative retry headers.

### 7. Door 7: Leftover Debug Endpoints & Git Leaks (60 Seconds)
* **The Flaw:** During rapid AI development, agents scaffold temporary endpoints like `/api/test-db`, `/debug-users`, or leave local `.env` files uncommitted in `.gitignore`.
* **The Exploit:** Automated web scanners ping newly launched domains for common debug routes and configuration files.
* **The Defensive Invariant:**
  * Never commit `.env` files to Git (`git ls-files "*.env"` must return 0 results).
  * Wrap all testing/debug routers in strict environment checks (`if (process.env.NODE_ENV !== 'production')`).
  * Run automated pre-launch audits (`/audit`) to verify cleanliness before deployment.

---

### Password Storage & Verification Standard (Bonus Invariant)
* **Never use two-way encryption or fast raw hashes (MD5, SHA-256)** for passwords. If an encryption key leaks alongside the database, every password becomes plaintext, and GPUs crack unsalted fast hashes at billions per second.
* **Use slow salted hashing:** Default to **Argon2id** (OWASP/NIST gold standard) or **bcrypt** (`cost` factor `10-12` with per-user salt) and verify via **constant-time comparison** (e.g., `bcrypt.compare`, `encoder.matches`).
* **CPU Saturation Guard:** Because slow hashes are intentionally CPU-heavy, balance cost factor against login concurrency and protect auth endpoints with per-client rate limiting.

---

## 📋 The Master Security Prompt (Copy-Paste for AI Sessions)

When asking any AI assistant (Antigravity, Cursor, Claude Code) to audit a project before production release, use this exact prompt:

```text
Perform an adversarial security audit on this project across the 7 critical doors of vibe-coded applications:

1. Client Bundle Secrets: Scan all client files and environment variables. Ensure no secret API keys, service roles, or database passwords are prefixed with VITE_ or exposed to the browser bundle.
2. Broken Object Authorization (BOLA): Review every mutating route. Verify that the server validates that the active session owns the target record ID, and does not trust user-supplied IDs in the payload.
3. Database-Level Security: Verify that Row Level Security (RLS) is enabled on all Supabase/PostgreSQL tables, scoped strictly to auth.uid().
4. Mass Assignment: Ensure no route passes unvalidated req.body directly into database inserts or updates. Require strict schema filtering (Zod/Joi stripUnknown).
5. Authoritative Calculations: Confirm that balances, permissions, and prices are computed exclusively on the server.
6. Rate Limiting: Check that authentication and expensive AI/external API endpoints return HTTP 429 when throttled.
7. Production Hygiene: Confirm that all debug/test routes and .env credentials are blocked in production.

Do not just tell me it is secure. List every route audited, show the diffs, and provide verification evidence.
```

---

## 🎯 Direct Application to Axiom Systems

* **AttendProof:** Door 2 (students cannot spoof attendance for other student IDs) and Door 3 (Supabase attendance tables locked with RLS to `auth.uid()`).
* **BudgetPH:** Door 4 (users cannot inject elevated balances or roles via `PATCH /api/wallets`) and Door 5 (server calculates wallet totals and currency conversions).
* **InstraPlan & ScholarShield:** Door 1 (Gemini API keys stay on backend/OmniRoute) and Door 6 (token bucket rate limiting on lesson plan and literature synthesis routes).
