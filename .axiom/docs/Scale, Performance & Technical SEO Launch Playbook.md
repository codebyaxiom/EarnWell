---
type: resource-guide
category: backend-api
applies_to: [web, frontend, backend, mobile]
when_to_read: "Before launching to 100+ users, optimizing slow SQL/N+1 queries, caching, or running technical SEO checks"
title: Scale, Performance & Technical SEO Launch Playbook
created: 2026-12-20
updated: 2026-12-20
tags:
  - performance
  - scaling
  - sql
  - n-plus-1
  - seo
  - pre-launch
---

# Scale, Performance & Technical SEO Launch Playbook

> Distilled from `Vibecodingiseasy` (11-point 1,000-user readiness), `Tech by aly` (N+1 queries & Well-Structured Queries), and `Josh Hoeg` (web performance & technical SEO launch checklists).

---

## 1. The 1,000-User Backend & Database Scale Checklist (11 Rules)

- [ ] **1. Real email provider:** Move off dev/sandbox sender limits onto a properly authenticated transactional email domain (SPF/DKIM/DMARC).
- [ ] **2. Index what you search:** Add B-tree/composite indexes on columns used in `WHERE`, `JOIN`, and `ORDER BY` clauses.
- [ ] **3. Speed up RLS policies:** Ensure Supabase/PostgreSQL Row Level Security predicates hit indexed columns and avoid expensive per-row subqueries.
- [ ] **4. Use the connection pooler:** Route serverless/burst traffic through a pooler (e.g., Supavisor transaction mode) instead of exhausting raw DB connections.
- [ ] **5. Kill N+1 queries:** Never fire one SQL query per loop/card item. Replace loop queries with either:
  - **1 query using `JOIN`**, or
  - **2 queries using `IN` / eager loading** (e.g., `prefetch_related`, `joinedload`, `:include`).
- [ ] **6. Paginate every list:** Enforce cursor or limit/offset pagination on all collection endpoints to cap payload size and DB scan time.
- [ ] **7. Cache what stays the same:** Cache read-heavy, slow-changing responses (`Cache-Control`, Redis/in-memory TTL, or CDN edge caching).
- [ ] **8. Retry AI calls with backoff:** Wrap LLM/external API calls in exponential backoff with jitter, bounded retries, and honest timeout UI feedback.
- [ ] **9. Slow jobs in a queue:** Offload heavy PDF parsing, OCR, bulk emails, and exports out of synchronous HTTP request handlers into background queues.
- [ ] **10. Check realtime limits:** Verify concurrent WebSocket/realtime subscription quotas and unsubscribe cleanly on unmount.
- [ ] **11. Load test before launch:** Run realistic concurrency probes (`autocannon`, `k6`, or `ab`) against staging before opening traffic.

**SQL Practice Reference:** *Well-Structured Queries* (57 interactive lessons covering window functions, indexes, SQL injection parameters, N+1 queries, durable pagination, concurrency, and live schema migrations).

---

## 2. Full-Stack Web Performance Checklist

- **Network & Payloads:** Cache API responses, compress API payloads (`gzip`/`brotli`), add a CDN for global static assets, and place a load balancer when scaling past one instance.
- **Media & Lists:** Compress images (WebP/AVIF), lazy-load offscreen images/routes, paginate long lists, and display loading skeletons during fetches.
- **Frontend Responsiveness:** Debounce search/filter inputs, eliminate unnecessary React/UI re-renders, split code into route chunks, minify JS/CSS, defer non-critical scripts, and prune unused dependencies.

---

## 3. Technical SEO Pre-Launch Checklist (Public Web Apps)

- [ ] Remove stray `noindex` meta tags or `X-Robots-Tag` headers from production routes.
- [ ] Add unique `<title>` and `<meta name="description">` tags per page.
- [ ] Add descriptive `alt` text to every informative `<img>`.
- [ ] Check Core Web Vitals (LCP, INP, CLS) in Lighthouse / PageSpeed Insights.
- [ ] Publish a valid `sitemap.xml` and `robots.txt`.
- [ ] Fix all broken internal and external links (`404` crawl check).

## Related Standards
- [[03 Resources/Pre-Launch Compliance, Privacy & Accessibility Checklist|Pre-Launch Compliance, Privacy & Accessibility Checklist]]
- [[03 Resources/Transactional Email Deliverability & DNS Authentication (SPF, DKIM, DMARC)|Transactional Email Deliverability]]
- [[03 Resources/System Design Quick-Reference (25 Core Concepts)|System Design Quick-Reference (25 Core Concepts)]]
