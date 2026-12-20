---
paths:
  - "frontend/**"
  - "client/**"
  - "src/**"
---

# 🎨 Frontend Architecture, Humanized UX & Design Standards

> This rule automatically activates ONLY when an AI agent reads or modifies frontend, client, or UI files.

---

## 1. Anti-AI-Veneer & Humanized UX Copy
* **No AI Tropes:** Strictly ban generic AI transition tropes and marketing fluff (*"Unlock your seamless potential," "Empower your daily workflow," "Oops! Something went wrong"*).
* **Assertive Technical English:** Provide clear, direct, and actionable copy.
* **Affirmative Receipts:** Every user action must provide affirmative feedback stating exactly what occurred, what was verified, and what comes next.

---

## 2. Design System & Theme Mandate
* **Strict Dark Mode:** Default to high-contrast dark themes (`#09090b` or `#0f172a` zinc/slate backgrounds, crisp typography, accessible contrast ratios) with an optional light toggle. Avoid muddy generic purple/cyan neon AI gradients.
* **Tactile Micro-Interactions & The 6 Kinetic Motion Standards:**
  - **Button Press:** Sinks to 95% on press (`active:scale-95 duration-100`), springs back on release.
  - **Pull to Refresh:** Rubber band resistance ratio of 0.35 (list moves only 35% of touch drag distance).
  - **Rolling Numbers:** Staggered digit odometer roll (`100ms` delay per column).
  - **Drag to Reorder:** Lifts to 105% (`scale-105 shadow-2xl`), adjacent cards slide smoothly.
  - **Card / Modal Expand:** Ease-out deceleration curve (`cubic-bezier(0.16, 1, 0.3, 1)` over 350ms).
  - **Affirmative Success:** Sequenced checkmark completion (`470ms` total: circle draws first, then check tick).
  - **Organic Tooltips & Drawers:** Scale outward from anchor arrows; drawers spring cleanly to snap thresholds.

---

## 3. Client Resilience & Error Telemetry
* **Exponential Backoff:** Wrap external API calls in retry logic with exponential backoff and friendly loading states ("Syncing check-in, please hold...") rather than throwing raw red toast banners on temporary network hiccups.
* **Client-Side Telemetry:** Intercept hardware failures (camera permissions, GPS accuracy dropouts, network timeouts) and stream diagnostic reports to `POST /api/telemetry/report`. Never let errors die silently in browser console logs.
* **Production Build Quarantine:** Ensure production bundling disables source maps (`build: { sourcemap: false }`) so unminified code and internal comments are never leaked to public visitors.

---

## 4. Practical UI Polish Checklist (20 Rules Summary)
*Reference: `D:\Axiom_Vault\03 Resources\Frontend Design & UI Architecture Skill.md`*
* **Typography & Alignment:** Left-align multi-line copy (`1`), keep body copy weight `400` (`3`), tight headline `line-height: 1.1` (`6`), sentence case UI labels (`8`), `align-items: baseline` for mixed-size text (`10`), larger top margin than bottom margin on headings (`15`), right-aligned tabular numbers in tables (`17`), and paired-text gap matching smaller text height (`18`).
* **Color, Depth & Dark Mode:** Blue-tinted grays (`4`), layered subtle shadows (`7`), tinted text on colored backgrounds (`9`), single hue per color ramp (`12`), and desaturated/muted brand accents in dark mode (`16`).
* **Buttons, Forms & States:** Label text ~half button width (`2`), horizontal padding > vertical padding (`13`), explicit button verbs like `"Pay $48.00"` (`14`), Delete separated from Save (`5`), persistent labels instead of placeholder-only inputs (`11`), CTAs in empty states (`19`), and prominent hero CTAs (`20`).
* **Proportion & Spacing:** *"Same, or very different"* (`< 10%` size difference looks accidental); `Heading >= 1.5x body`; spacing equal or double.
* **Typography Loading:** Avoid starter default `system-ui`; pick 1 domain-matched font family with 2 weights (`400`/`700`) and verify `.woff2` `200` load with `display=swap`.
* **Mobile A11y:** Never disable browser zoom (`user-scalable=no`); keep interactive hit targets `>= 24px` (ideally `44px` on touch).
