---
type: resource-guide
category: frontend-ui
applies_to: [web, frontend, mobile]
when_to_read: "When adding button feedback, animations, toasts, drawers, pull-to-refresh, or modals"
title: Micro-Interactions & Motion Design Standards  -  The 6 Alive Motions
created: 2026-11-21
updated: 2026-12-20
tags:
  - ui-design
  - ux-design
  - motion-design
  - micro-interactions
  - frontend
  - tailwind
---

# 🎭 Micro-Interactions & Motion Design: The 6 Alive Motions

> **Core Philosophy:** Most AI-generated interfaces feel cheap because their elements abruptly snap into existence. High-craft, production-grade applications feel tactile and alive because state changes respect physical momentum, spring curves, and progressive feedback.

---

## 🗺️ The 6 Micro-Interactions That Make an Interface Feel Alive

```mermaid
flowchart TD
    App["Tactile & Alive Interface"] --> M1["1. Bottom Sheet\nFollows finger gesture, springs to snap point"]
    App --> M2["2. Tooltip\nGrows outward from anchor arrow, never pops"]
    App --> M3["3. Thinking Dots\n100ms staggered wave in expanding bubble"]
    App --> M4["4. Toast Stacking\nSlides up 64px, previous toast steps back"]
    App --> M5["5. File Dropzone\nLifts 105% on grab, lands with settle bounce"]
    App --> M6["6. Affirmative Success\nCheckmark draw with real-gravity celebration"]
```

---

## 🎨 Detailed Breakdown & Implementation Patterns

### 01. Bottom Sheet / Drawer Modal
* **The Cheap Default:** Modal appears instantly with a flat dark overlay backdrop (`display: block`).
* **The Alive Motion:** Follows touch/drag gesture velocity. When released, uses cubic-bezier spring physics (`cubic-bezier(0.16, 1, 0.3, 1)`) to settle cleanly into its nearest snap threshold.
* **Axiom Use Case:** AttendProof mobile session selector and student check-in details drawer.

### 02. Organic Tooltips
* **The Cheap Default:** A black box abruptly appears over an icon on hover.
* **The Alive Motion:** The tooltip scales outward from its arrow anchor point (`transform-origin: bottom center; from scale-90 opacity-0 to scale-100 opacity-100` over 150ms). It emerges organically from the element rather than popping.
* **Axiom Use Case:** BudgetPH budget categorization badges and AttendProof gesture confidence badges.

### 03. Staggered Thinking / Typing Indicator
* **The Cheap Default:** A generic spinning loader icon that freezes while waiting for API responses.
* **The Alive Motion:** Three dots rising and falling 100ms apart inside a softly breathing bubble (`animate-bounce [animation-delay:-0.3s]`, `[-0.15s]`, `[0s]`).
* **Axiom Use Case:** InstraPlan AI lesson plan streaming and Axiom Companion voice processing loops.

### 04. Stacked Toast Notifications
* **The Cheap Default:** A notification flashes on screen and immediately covers or displaces the previous notification.
* **The Alive Motion:** New toast slides up 64px (`translate-y-0 opacity-100`). If a prior toast is still active, it gracefully steps backward (`scale-95 opacity-80 -translate-y-2`), creating visual depth and zero jarring layout shift.
* **Axiom Use Case:** Error telemetry notifications and AttendProof check-in receipts.

### 05. File Dropzone Elevation
* **The Cheap Default:** Border color changes abruptly from gray to blue on drag-over.
* **The Alive Motion:** The dropzone visually elevates (`scale-105 shadow-2xl border-primary`) as if reacting to the gravitational weight of the incoming file. When the file is dropped, it settles with a gentle deceleration bounce.
* **Axiom Use Case:** AttendProof CSV student roster imports and ScholarShield PDF manuscript uploads.

### 06. Affirmative Success & Celebration Physics
* **The Cheap Default:** Text changes from "Submitting..." to "Submitted" with zero celebratory confirmation.
* **The Alive Motion:** An animated SVG checkmark draws its path stroke over 250ms, followed by subtle physics-based particle confetti or a soft haptic pulse.
* **Axiom Use Case:** Flag ceremony check-in confirmed receipt (AttendProof) and monthly budget target reached (BudgetPH).

---

## ⏱️ The 6 Exact Kinetic Constants of Premium Apps (Motion UI Standard)

Premium apps (Linear, Stripe, Apple, Cash App) do not feel faster because of raw compute speed; they feel premium because their motion physics are mathematically calibrated:

| Interaction | Kinetic Rule | Timing & Physics Formula | Implementation / Token |
| :--- | :--- | :--- | :--- |
| **01. Button Press** | Sinks to 95%, springs back on release | `scale(0.95)`, spring release | `active:scale-95 transition-transform duration-100 ease-out` |
| **02. Pull to Refresh** | Finger moves 100%, list moves only 35% | Rubber band drag dampener: `0.35` | `touchDeltaY * 0.35` drag resistance |
| **03. Rolling Number** | Digits roll into place staggered 100ms apart | Slot machine stagger: `100ms` per column | `animation-delay: calc(var(--digit-index) * 100ms)` |
| **04. Drag to Reorder** | Lifts to 105%, others slide out of way | Elevation: `scale(1.05)`, shadow-2xl | `scale-105 shadow-2xl z-50 transition-all 200ms ease` |
| **05. Card / Modal Expand** | Fast first, then slows down smoothly | Ease-out deceleration curve, `350ms` | `duration-350 ease-out (cubic-bezier(0.16, 1, 0.3, 1))` |
| **06. Success Checkmark** | Circle stroke draws first, then checkmark tick | Sequenced stroke: `470ms` total duration | Circle `0-250ms`, Check tick `250-470ms` |

---

## 🛠️ Tailwind & CSS Quick Tokens for Axiom Projects

```css
/* Standard spring easing for alive micro-interactions */
.ease-spring {
  transition-timing-function: cubic-bezier(0.16, 1, 0.3, 1);
}

/* Tactile button press active state */
.btn-tactile {
  transition: transform 150ms cubic-bezier(0.16, 1, 0.3, 1), box-shadow 150ms ease;
}
.btn-tactile:active {
  transform: scale(0.96);
}

/* Tooltip organic reveal */
.tooltip-grow {
  transform-origin: bottom center;
  transition: transform 150ms cubic-bezier(0.16, 1, 0.3, 1), opacity 150ms ease;
}
```

---

## 🎬 The 20 Practical UI Animation Rules (Charles Liu)

1. **Ease-out for entrances:** Decelerate elements smoothly into place.
2. **Dropdowns at `150-250ms`:** Keep menus snappy without feeling jarring.
3. **Stagger list rows by `30ms`:** Reveal sequential rows smoothly without dragging.
4. **Scale to `0.97` on press:** Subtle tactile depression (`0.95-0.97`) on click/tap.
5. **Stretch moving knobs `12%`:** Give switches/sliders elastic momentum during travel.
6. **Stagger as details settle:** Bring secondary metadata in slightly after the primary frame.
7. **Arcs (or smooth `ease-in-out`) for object movement:** Prefer natural curved or eased paths over rigid linear diagonals.
8. **Pulse to confirm success:** Gentle pulse or checkmark stroke reinforces completed actions.
9. **`ease-in-out` (`300ms`) for moves:** Avoid robotic `linear` transitions for state shifts.
10. **Start popovers at `scale(0.95)`:** Never pop overlays abruptly from `scale(0)`.
11. **Enter from the trigger:** Originate expansion animations from the button/anchor clicked.
12. **Exit to the trigger:** Collapse modals/popovers back toward their source trigger.
13. **No bounce on everyday UI:** Reserve spring overshoot for playful moments, not data/productivity controls.
14. **Do not tween while held:** Track drag/pointer gestures 1:1 with zero artificial lag while pressed.
15. **Make exits `20%` shorter than entrances:** Let users dismiss faster than elements appear.
16. **Overlap old and new states:** Cross-transition states rather than leaving blank gaps between them.
17. **Use masks for reveals and color transitions:** Clip-path/mask wipes produce cleaner shifts than blunt swaps.
18. **Crossfade icons with subtle blur:** Soften icon swaps (`opacity` + micro-blur) for crisp continuity.
19. **Rubber band past bounds:** Apply diminishing drag resistance beyond scroll/panel limits instead of hard stops.
20. **Reuse the same `layoutId`:** Use shared-element layout IDs (e.g., Framer Motion / Motion) so the same element morphs seamlessly instead of duplicating.
