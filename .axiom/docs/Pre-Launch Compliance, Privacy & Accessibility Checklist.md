---
type: resource-guide
category: security
applies_to: [web, mobile]
when_to_read: "Before launch or deployment, when building forms, privacy notices, or UI accessibility"
title: Pre-Launch Compliance, Privacy & Accessibility Checklist
created: 2026-12-06
updated: 2026-12-20
tags:
  - pre-launch
  - compliance
  - privacy
  - accessibility
  - audit
---

# Pre-Launch Compliance, Privacy & Accessibility Checklist

> **Workflow Philosophy ("Keep the nod"):** Adapted from Numa by Animiste's pre-launch checklist (*"20 things to have your agent do so your app isn't exposed at launch"*). Hand off the tedious legwork to the AI agent (auditing forms, checking third-party SDKs, scanning contrast and `alt` text, drafting missing policy pages), while keeping final legal and business sign-off with the developer.
> **Disclaimer:** This is an operational engineering checklist, not formal legal advice.

---

## 1. Legal & Policy Foundations

- [ ] **1. Privacy policy:** Dedicated `/privacy` route explaining what data is collected, why, how long it is kept, and third-party processors used.
- [ ] **2. Terms of service:** Dedicated `/terms` route defining acceptable use, account rules, liability limits, and governing jurisdiction.
- [ ] **3. Refund policy:** Clear cancellation, billing cycle, and refund eligibility rules wherever payments or subscriptions exist.
- [ ] **4. Cookie policy:** Documented list of essential vs. analytics/marketing cookies or local storage tokens used by the app.
- [ ] **16. Business details:** Visible operator/entity name, contact email, and physical/support details in footer or legal pages.
- [ ] **19. License stock images:** Verify every photo, illustration, icon pack, and font asset has commercial usage clearance or valid open-source attribution.

**What the AI agent checks:** Verify routes/links exist in footer and signup flows; scan `assets/` and `public/` for unattributed third-party media.

### Paying-User / B2B SaaS Additions (The Faction Group LLC)
Before onboarding your first paying or institutional customer, also confirm:
- [ ] **Data Processing Agreement (DPA):** Defines obligations whenever processing personal data on behalf of B2B/institutional clients.
- [ ] **Master Service Agreement (MSA):** Governs commercial terms, SLAs, support scope, and liability caps for business customers.
- [ ] **Cyber Liability Insurance:** Purchased/underwritten policy protecting against breach costs (AI can draft legal documents for human/lawyer review, not underwrite insurance).

---

## 2. Consent, Data Minimization & User Control

- [ ] **5. Cookie consent banner:** Block non-essential tracking scripts until explicit user consent where required; offer clear Accept/Reject choices.
- [ ] **6. Check form consents:** Ensure signup, contact, and lead-capture forms have explicit, unchecked-by-default consent checkboxes linked to Privacy/Terms.
- [ ] **7. Collect only needed data:** Audit database schemas and signup forms to strip unnecessary PII (YAGNI for user data; avoid collecting birthdays, phone numbers, or addresses unless strictly needed).
- [ ] **8. Audit third-party SDKs:** Inspect `package.json`, `<script>` tags, and analytics/error-reporting SDKs to confirm no silent trackers or unvetted scripts are bundled.
- [ ] **17. Age consent for kids:** Enforce minimum-age confirmation or parental consent gates if minors can access the service.
- [ ] **18. Unsubscribe link:** Include a functioning one-click unsubscribe / opt-out mechanism in all non-transactional emails and SMS notifications.
- [ ] **20. Data deletion option:** Provide a self-service account/data deletion flow or documented deletion request path (aligned with RA 10173 Data Privacy Act and GDPR).

**What the AI agent checks:** Inspect `package.json`, `index.html`, form components, email/SMS templates, and user-deletion endpoints/UI.

---

## 3. Commercial Honesty & Anti-Dark-Patterns

- [ ] **9. Remove dark patterns:** Eliminate pre-checked opt-ins, hidden cancel buttons, forced continuity traps, or deceptive countdown timers.
- [ ] **10. No hidden fees:** Surface total pricing, taxes, and recurring billing terms clearly before checkout or commitment.
- [ ] **11. No fake reviews:** Use only genuine, verified user testimonials or remove placeholder quote sections before launch.
- [ ] **12. No unsupported claims:** Strip unverified superlatives ("100% guaranteed", "scientifically proven", fake compliance badges) from landing copy.

**What the AI agent checks:** Audit pricing tables, checkout flows, testimonial arrays, and hero/marketing copy for placeholder or unsubstantiated claims.

---

## 4. Accessibility (A11y) Essentials

- [ ] **13. Add `alt` text:** Ensure every informative `<img>` has descriptive `alt` text (and purely decorative images use `alt=""` or `aria-hidden="true"`).
- [ ] **14. Fix color contrast:** Verify body text, muted labels, and button text meet WCAG AA contrast ratios (`>= 4.5:1` normal text, `>= 3:1` large text) in both dark and light modes.
- [ ] **15. Keyboard navigation:** Confirm all interactive controls use native `<button>`/`<a>`, visible `focus-visible` outlines, logical `Tab` order, and `Escape` dismissal for modals/drawers.

**What the AI agent checks:** Automated regex scan in `audit_app.ps1` Gate 10 for missing `alt` attributes, manual contrast token review, and interactive element semantics.

---

## Related Standards
- [[03 Resources/The 7 Doors of AppSec - Locking Vibe-Coded Applications|The 7 Doors of AppSec]]
- [[03 Resources/Frontend Design & UI Architecture Skill|Frontend Design & UI Architecture Skill]]
- [[03 Resources/Transactional Email Deliverability & DNS Authentication (SPF, DKIM, DMARC)|Transactional Email Deliverability & DNS Authentication]]
