# EarnWell

Offline-first personal budgeting mobile app and cloud sync API combining payday allocation, adjustable 50/30/20 splitting, and a Start-of-Day Daily Spendable engine with integer-centavo precision.

- **Live Sync API Health:** [https://earnwell-nu.vercel.app/api/system/health](https://earnwell-nu.vercel.app/api/system/health)
- **Android Package:** `com.axiom.earnwell` (signed release APK, 19.6 MB)
- **Verification:** `56/56` Flutter tests | `9/9` backend E2E & security tests | `0` analyze issues

---

## Core Architecture & Features

### 3-Layer Budgeting Engine (Integer Centavos)
All monetary values are stored as `INTEGER` minor units (`amount_centavos`, e.g. `PHP 20,000.00 = 2000000`) with deterministic remainder absorption so splits always sum to 100% with zero floating-point drift.

1. **Off-the-Top Protection:** Separates payslip deductions (confirmed without double-deducting) from manual bills and loans, with a **Deficit Guard** if commitments exceed net pay.
2. **Adjustable 50/30/20 Split:** Allocates remaining cash across `Needs`, `Wants` (split between Fun Money and Bucket List), and `Savings` with per-payday overrides.
3. **Start-of-Day Daily Spendable:** Converts `Needs` into a daily allowance that rolls unspent amounts forward and recalibrates automatically on overspend. Includes **Reconcile Cash on Hand** to reset drift smoothly with 1-tap undo.

### Goals, Loans & Leftovers
- **Toggleable Savings Goals:** Emergency, sinking, investment, and custom goals with ON/OFF toggles that auto-rebalance weights (falling back to `Unassigned Savings` if all goals are off or full).
- **Priority Bucket List:** Waterfall funding with an optional 7-day cooling-off timer and local-only compressed WebP images.
- **Flexible Family Loans:** Informal loans excluded from mandatory deductions and Deficit Guard, repaid cleanly from leftovers, extra income, or direct chunk payments.
- **4-Way Leftover Engine:** Sweep leftover cycle funds to Savings, roll over, start fresh, or pay down flexible loans.

### Offline-First Mobile UX (Flutter)
- Dark-mode-first interface (`#09090b`) with optional light toggle and 4 primary tabs (`Today`, `Allocate`, `Goals`, `Insights`) plus a center Quick Entry sheet.
- Deterministic offline quick-entry parser (`"jollibee 180"`, `"1.2k groceries"`) backed by self-learning local `keyword_rules` and a 1-tap confirm strip.
- 6 toggleable local notifications (`inexactAllowWhileIdle`), Biometric/PIN app lock, Hide Amounts mode, and local JSON backup/restore.

### Cloud Sync Backend (Express + Supabase)
- **Dependency-Inversion Storage Layer:** `sqliteAdapter` (`node:sqlite` WAL) for zero-overhead local dev and isolated E2E tests; `postgresAdapter` for production Supabase PostgreSQL with Row-Level Security (RLS).
- **Topological Single-Transaction Sync (`POST /api/sync`):** Claims offline `local_owner` records on first sign-in and upserts parent tables before children with delta pulls.
- **Security Hardening:** `trust proxy` enabled, Zod `stripUnknown` payload validation, bcrypt + JWT with `token_version` revocation, optional `INVITE_CODE` lock, and per-route rate limiters.

---

## Repository Structure

```text
EarnWell/
├── mobile/                  # Flutter client (Dart, sqflite, local_auth, notifications)
├── backend/                 # Node.js + Express REST & sync API (SQLite / Supabase Postgres)
│   ├── .env.example         # Local environment variable template (no real secrets)
│   └── tests/e2e.test.js    # Isolated backend E2E & security test suite
└── .github/workflows/ci.yml # Automated analyze, tests, and signed APK CI workflow
```

---

## Local Setup

1. **Backend:** Copy `backend/.env.example` to `backend/.env`, fill in local values, install dependencies, and run the backend dev server (default port `3011`) or tests (isolated port `3111`). Never commit real `.env` files.
2. **Mobile:** From `mobile/`, run `flutter pub get`, `flutter analyze`, and `flutter test`.
3. **Production Deployment:** Deployed on Vercel (`earnwell-nu.vercel.app`) backed by Supabase PostgreSQL (`ap-southeast-1`, 11 normalized tables with RLS enabled). Release signing keystores are stored strictly outside git.

---

## Author

**Jerald C. Palecpec** (`codebyaxiom`)
BSCS Instructor & Independent Full-Stack / Mobile Developer | Philippines (`UTC+8`)
- GitHub: [https://github.com/codebyaxiom](https://github.com/codebyaxiom)
- Email: jeraldpalecpec0418@gmail.com
