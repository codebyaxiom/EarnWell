---
type: resource-guide
category: frontend-ui
applies_to: [web, frontend, mobile]
when_to_read: "When creating or styling React/Flutter views, dark mode palettes, typography, or buttons"
title: Frontend Design & UI Architecture Skill
created: 2026-09-08
updated: 2026-12-20
tags:
  - frontend
  - ui-ux
  - tailwind
  - claude-code
  - design-system
---

# 🎨 Frontend Design & UI/UX Architecture Skill

> [!abstract] Overview
> This specification is globally registered in `~/.claude/CLAUDE.md`. It automatically instructs Claude Code and other IDE agents to write modern, sleek, production-grade frontend interfaces without needing external heavy agent loops.

---

## 1. Visual Aesthetics & Design System
* **Modern Aesthetic:** Clean, premium, developer-focused UI (inspired by Linear, Vercel, shadcn/ui, Supabase).
* **Color Palette:** Balanced neutrals. Prefer zinc/slate scales (`bg-zinc-950`, `bg-zinc-900`, `border-zinc-800/80`, `text-zinc-100`).
* **Micro-Details:** Add subtle borders (`border border-zinc-800`), refined drop shadows, and soft ambient glows (`shadow-sm`, `ring-1 ring-white/10`).
* **Banned Patterns:** NEVER produce raw unstyled HTML elements, generic purple/blue gradients, harsh pure black-and-white contrast without borders, or unformatted data tables.

## 2. Component Hierarchy & UX Details
* **Icons:** Always use modern, consistent icon libraries (Lucide React / Heroicons / Phosphor). Never use emojis as primary interface icons.
* **Interactive States:** Every button, card, and input MUST have:
  * Smooth transitions: `transition-all duration-150 ease-in-out`
  * Hover states: `hover:bg-zinc-800 hover:border-zinc-700`
  * Focus rings: `focus-visible:ring-2 focus-visible:ring-emerald-500`
  * Loading & Disabled states: `disabled:opacity-50 disabled:cursor-not-allowed`
* **Typography:** Clear hierarchy. Subtitles and metadata should use `text-xs font-medium text-zinc-400`. High-impact titles should use `text-2xl font-semibold tracking-tight text-zinc-100`.

## 3. Responsive Layouts & Structure
* **Mobile-First Grid & Flexbox:** Use responsive grid patterns (`grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6`).
* **Empty & Loading States:** Always provide skeleton loaders or clean empty states (`"No items found"`) with an illustration or actionable button.
* **Overflow Handling:** Constrain cards and tables (`overflow-hidden`, `text-ellipsis`, custom slim scrollbars).

## 4. Code Standards
* Write clean TypeScript with strict typing.
* Keep components modular, self-contained, and maintainable.

---

## 5. The 20 Practical UI Polish Rules (Dan Liu & Emil Kowalski)

1. **Left-align long text:** Left-align multi-line paragraphs instead of centering (`p { text-align: left; }`).
2. **Text fills half the button:** Size buttons so label text fills roughly half the button width rather than cramped or overly wide shells.
3. **Keep body text regular:** Keep body copy at regular weight (`400`) so bold weights stand out cleanly.
4. **Tint your grays blue:** Add a subtle blue undertone to neutral grays (e.g., `--gray-100: #f0f2f9` or slate/zinc scales).
5. **Keep Delete far from Save:** Separate destructive actions visually and spatially from primary save/confirm actions.
6. **Tight headline line height:** Use tight `line-height` (`~1.1`) on multi-word headings and hero titles.
7. **Layer your shadows:** Stack multiple small, subtle shadows (`shadow-sm` / layered CSS shadows) instead of one heavy diffuse blur.
8. **Use sentence case:** Use sentence case rather than Title Case for UI labels, navigation items, and buttons.
9. **Tint text on color:** Tint text placed over colored surfaces using a darker/lighter shade of that hue instead of pure black.
10. **Align on the baseline:** Align mixed-size inline text (such as `$24` + `/ month`) with `align-items: baseline` instead of `align-items: center`.
11. **Labels, not placeholders:** Always provide persistent visible input labels rather than relying on placeholders that disappear when typing.
12. **One hue per color:** Keep a consistent hue angle across light/dark shades of a given color token.
13. **More padding on the sides:** Give buttons, badges, and pills noticeably more horizontal padding than vertical padding (e.g., `px-4 py-2`).
14. **Say what buttons do:** Use explicit action copy (`"Pay $48.00"`, `"Save attendance"`) instead of vague labels (`"Submit"`, `"OK"`).
15. **More space above headings:** Put more vertical margin above headings than below them (`margin: 40px 0 8px`) to anchor sections clearly.
16. **Mute colors in dark mode:** Desaturate and soften bright brand/accent colors in dark mode to avoid visual vibration.
17. **Right-align numbers:** Right-align numeric columns (prices, totals, counts) in tables with `tabular-nums` so digits align vertically.
18. **Gap = small text's height:** When stacking paired text elements (such as label + value or title + subtitle), set the gap equal to the smaller text's height.
19. **Add a CTA to empty states:** Never show a dead-end empty screen; always include a clear call-to-action button.
20. **Bigger landing page CTAs:** Make primary landing-page hero CTAs slightly larger and bolder than feels comfortable so the primary action is unmistakable.

---

## 6. Proportion, Typography & Anti-Slop Verification (Design Motion & Web Guidelines)

- **Contrast & Proportion (`Design Motion`):** Follow *"Same, or very different"* (size differences under `10%` look accidental). Enforce `Heading >= 1.5x body` (e.g., `24px` heading / `16px` body) and spacing *"Equal, or double"* (avoid awkward near-matches like `12px` vs `14px`).
- **4 Typography Decisions (`Design Motion`):**
  1. Never ship the starter template default `system-ui, sans-serif` on every product.
  2. Pick a domain-matched typeface (e.g., `Lora` for banking, `Montserrat` for fintech, `Bricolage Grotesque` for craft/tools).
  3. Load real webfonts in `<head>` with `display=swap` and verify `.woff2` returns `200` in DevTools Network so visitors never silently fall back to system fonts.
  4. Stick to **1 font family and 2 weights (`400` and `700`)** across a clear size scale (`48/700`, `24/700`, `18/400`, `14/400`) instead of mixing 3+ mismatched fonts.
- **Mobile A11y & Real-Browser Verification (`hayder.developer`):** Never disable browser zoom (`user-scalable=no` is prohibited). Keep interactive hit targets `>= 24px` (ideally `44px` on mobile touch screens). Inspect rendered pages in a real browser (Playwright / Antigravity browser) before shipping.
- **Optional Reference Ecosystem:** Awesome `DESIGN.md` (`VoltAgent`), Vercel `web-design-guidelines`, and Microsoft Playwright MCP (adopt selectively without installing bloated skill packs).
