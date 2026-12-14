---
type: resource-guide
category: backend-api
applies_to: [web, backend]
when_to_read: "When implementing OTP emails, password resets, notifications, or DNS SPF/DKIM/DMARC"
title: Transactional Email Deliverability & DNS Authentication (SPF, DKIM, DMARC)
created: 2026-11-21
updated: 2026-11-21
tags:
  - email
  - deliverability
  - dns
  - spf
  - dkim
  - dmarc
  - devops
  - appsec
  - resend
  - sendgrid
---

# 📬 Transactional Email Deliverability & DNS Authentication (SPF, DKIM, DMARC)

> **Core Axiom:** You can write the cleanest authentication system in the world, but if your password reset, OTP verification, or magic link lands in the user's Spam folder, your application is functionally broken. Deliverability is not an afterthought; it is an infrastructure-level security requirement.

---

## 🛑 The Vibe-Coder Email Trap: Why App Emails Land in Spam

When developers connect an email provider (Resend, SendGrid, Postmark, AWS SES, or Brevo) inside an AI-assisted project, they frequently make two critical errors:
1. **Testing with Vendor Sandboxes:** Sending production verification links from shared vendor test domains (e.g. `onboarding@resend.dev` or `noreply@supabase.co`), which are instantly throttled or flagged as spam by Google.
2. **Missing DNS Identity:** Adding an API key to `.env` without provisioning the three mandatory DNS records on their domain.

In 2024 and beyond, Google and Yahoo enforce strict sender requirements. Incoming messages without authenticated DNS proof are flagged as spam, tagged with unverified sender banners, or rejected at the SMTP gateway.

---

## 🗺️ The DNS Authentication Handshake

```mermaid
sequenceDiagram
    autonumber
    actor User as User
    participant App as Application Backend
    participant ESP as Email Provider (Resend/SendGrid)
    participant DNS as Domain DNS (Cloudflare/Route53)
    participant Gmail as Receiving Mail Server (Gmail)

    User->>App: Clicks "Forgot Password" / Registers
    App->>ESP: API Call: Send OTP from auth@yourdomain.com
    ESP->>ESP: Sign payload with Private DKIM Key
    ESP->>Gmail: SMTP Dispatch with DKIM-Signature header
    Gmail->>DNS: Query SPF TXT record for yourdomain.com
    DNS-->>Gmail: Returns authorized IPs and includes
    Gmail->>DNS: Query DKIM public key at selector._domainkey.yourdomain.com
    DNS-->>Gmail: Returns RSA/Ed25519 public key
    Gmail->>DNS: Query DMARC TXT record at _dmarc.yourdomain.com
    DNS-->>Gmail: Returns policy (p=reject / p=quarantine)
    Gmail->>Gmail: Verify SPF pass, DKIM signature match, and DMARC alignment
    Gmail-->>User: Delivers directly to Primary Inbox
```

---

## 🛡️ The 3 Essential Free DNS Records

Every production domain sending email must configure three free DNS records.

### 1. SPF (Sender Policy Framework)
* **What it does:** Lists which mail servers and IP addresses are authorized to send email on behalf of your domain.
* **DNS Location:** TXT record on the root domain (`@` or `yourdomain.com`).
* **Example Syntax:**
  ```text
  v=spf1 include:resend.com include:sendgrid.net ~all
  ```
* **Critical Rules:**
  * **Only ONE SPF record per domain:** Having multiple TXT records starting with `v=spf1` invalidates SPF entirely. All providers must be combined into a single line.
  * **10 DNS Lookup Limit:** SPF specifications allow a maximum of 10 nested DNS lookups. Exceeding 10 results in a `PermError` and failed delivery.
  * **Qualifiers:** Use `~all` (Softfail: accept but flag if misaligned during setup) or `-all` (Hardfail: reject unauthorized IPs once fully configured).

### 2. DKIM (DomainKeys Identified Mail)
* **What it does:** Provides mathematical, cryptographic proof that the email was actually sent by the domain owner and was not intercepted or altered in transit.
* **DNS Location:** CNAME or TXT record at `[selector]._domainkey.yourdomain.com`.
* **Example Syntax (CNAME mode):**
  ```text
  Name: resend._domainkey
  Type: CNAME
  Target: dkim.resend.com.
  ```
* **Critical Rules:**
  * **Selector Isolation:** Different providers use different selectors (e.g. `s1`, `k1`, `resend`), allowing multiple sending services to coexist on one domain without conflict.
  * **DKIM Alignment:** The domain in the `d=` tag of the `DKIM-Signature` header must match or align with the domain in the visible `From:` header.

### 3. DMARC (Domain-based Message Authentication, Reporting & Conformance)
* **What it does:** Instructs receiving mail servers what action to take if an incoming email fails SPF or DKIM checks, and specifies where to send forensic failure reports.
* **DNS Location:** TXT record at `_dmarc.yourdomain.com`.
* **Example Syntax (Production Quarantine/Reject):**
  ```text
  Name: _dmarc
  Type: TXT
  Value: v=DMARC1; p=quarantine; rua=mailto:dmarc-reports@yourdomain.com; aspf=r; adkim=r; pct=100
  ```
* **Policy Parameters:**
  * `p=none`: Monitoring mode. Collects reports without affecting email delivery. Use during initial setup.
  * `p=quarantine`: Delivers failed messages directly to the Spam folder.
  * `p=reject`: Blocks failed messages outright at the server level. Recommended for locked production systems.
  * `rua=mailto:...`: Destination email for daily aggregate XML deliverability reports.
  * `aspf=r` and `adkim=r`: Relaxed alignment mode for SPF and DKIM.

---

## 🏗️ Production Architecture Standards

### Rule 1: Subdomain Isolation (Transactional vs. Marketing)
Never send marketing newsletters or product updates from the same domain or subdomain that handles transactional authentication emails.
* **Transactional (Critical):** `auth.yourdomain.com` or `mail.yourdomain.com`
  * Used for: OTP codes, password resets, payment receipts, security alerts.
  * Sender reputation remains pristine because users rarely mark password resets as spam.
* **Marketing (High Risk):** `news.yourdomain.com` or `marketing.yourdomain.com`
  * Used for: Product announcements, promotional discounts, newsletters.
  * If marketing campaigns trigger spam complaints, your transactional authentication delivery is completely insulated and unaffected.

### Rule 2: Custom Return-Path Alignment
* Configure a custom `return-path` (e.g. `bounces.yourdomain.com`) in your DNS.
* Without a custom return-path, bounces route back to the ESP's shared domain (e.g. `sendgrid.net`), which causes SPF alignment to fail strict DMARC checks.

### Rule 3: Zero-Trust Endpoint Protection
Email endpoints (such as `POST /api/auth/forgot-password` and `POST /api/auth/resend-verification`) are prime targets for automated abuse:
* **The Attack:** Attackers script 10,000 requests to your reset endpoint, using your paid email quota to spam external victims (mailbombing) or drain your API balance.
* **Defensive Invariant:**
  * Enforce strict IP and user rate limiting (maximum 3 requests per 15 minutes per IP/email).
  * Require Cloudflare Turnstile or CAPTCHA on unauthenticated reset forms.
  * Return identical HTTP 200 responses whether the email exists in the database or not (prevents user enumeration).

### Rule 4: Prohibition of Test Sender Addresses in Production
* AI agents must never commit or deploy default sandbox senders (`onboarding@resend.dev`, `test@mailgun.org`, `noreply@supabase.co`) in production environment files.
* Every production environment must define:
  ```env
  EMAIL_FROM="Security Team <security@auth.yourdomain.com>"
  EMAIL_REPLY_TO="support@yourdomain.com"
  ```

---

## 📋 Production Readiness Checklist

Before taking an application with email notifications live, verify:
- [ ] Single valid SPF TXT record on root and sending subdomains (`<= 10` lookups).
- [ ] DKIM CNAME/TXT records active and verified in ESP dashboard.
- [ ] DMARC TXT record deployed at `_dmarc.yourdomain.com` with at least `p=quarantine`.
- [ ] Subdomain isolation configured (`auth.domain.com` for transactional).
- [ ] Custom return-path CNAME configured for bounce handling.
- [ ] Strict rate limiter active on all public email-triggering routes.
- [ ] Production `.env` uses verified domain sender (`EMAIL_FROM`).
