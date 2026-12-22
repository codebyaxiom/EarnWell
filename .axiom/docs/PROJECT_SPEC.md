---
type: project-spec
status: in-progress
tier: cloud
project_name: "EarnWell"
target_path: "D:\\Projects\\mobile_projects\\EarnWell"
tech_stack: [Flutter, Dart, SQLite, Express, Node.js, Supabase, PostgreSQL, Vercel]
created: 2026-12-13
updated: 2026-12-22
tags:
  - project
  - coding
  - mobile
  - flutter
  - fintech
  - budgeting
---

# EarnWell: Living Specification & Architectural Blueprint

> **Status:** Phase 5 Complete (`Mobile-to-Cloud Sync Wiring`) - Ready for Phase 6 (`Audit, Deploy & Signed Release`)  
> **Author:** Jerald (`codebyaxiom`)  
> **Workspace:** `D:\Projects\mobile_projects\EarnWell`  
> **Android Package ID:** `com.axiom.earnwell`  
> **Allocated Ports:** Backend Dev: `3011` | Isolated Test Harness: `3111`  
> **Timezone Anchor:** `Asia/Manila (UTC+8)`  
> **Infrastructure Cost:** PHP 0/month (V1)

---

## 1. Plan-First Governance & System Intent

1. **Plan-First & Conflict-Flagging Gate:** Before implementing any new idea, route, screen, or schema change, check this living spec (`PROJECT_SPEC.md`) first. If a new request conflicts with a locked decision, introduces V2 scope creep, breaks schema normalization, or creates a math/UX gap, pause and address the conflict explicitly with Jerald before modifying code.
2. **Fresh Architecture (Separate from BudgetPH v2):** EarnWell is a ground-up mobile-first build designed to fix the complexity and 12-screen ERP clutter of BudgetPH v2 while keeping proven financial math (Start-of-Day Daily Spendable, 3-Way Leftover Engine) and mobile/security engineering patterns from [[01 Projects/AxiomTask|AxiomTask]].
3. **3-Layer Combined Budgeting Engine (Integer Centavos):**
   - **Step 1 (Off-the-Top Protection):** Deduct manual bills and manual loans first (with Deficit Guard if commitments exceed net pay).
   - **Step 2 (Adjustable 50/30/20 Split):** Split the remaining allocatable cash across `Needs` (50%), `Wants` (30%), and `Savings` (20%) with custom percentage overrides per payday.
   - **Step 3 (Start-of-Day Daily Spendable):** Convert `Needs` into a daily survival allowance that rolls unspent amounts forward and recalibrates honestly on overspend.
   - **Integer Centavo Standard:** Store all money values as `INTEGER` minor units (`amount_centavos`, e.g. `PHP 20,000.00 = 2000000`) with deterministic remainder absorption so all splits sum to 100% with zero floating-point drift.

```mermaid
flowchart TD
    Payday["Net Salary Received (after ticked Payslip Deductions)"] --> Step1["Step 1: Off-the-Top Manual Bills & Loans"]
    Step1 --> DeficitCheck{"Bills + Loans > Net Pay?"}
    DeficitCheck -- Yes --> DeficitGuard["Deficit Guard: Warn Shortfall / Defer Bill / Tap Savings (Remainder = 0)"]
    DeficitCheck -- No --> Remainder["Allocatable Remainder = Net Pay - Bills & Loans"]
    Remainder --> Split["Step 2: Adjustable 50 / 30 / 20 Split"]
    Split --> Needs["50% Needs -> Daily Spendable = Needs / Remaining Days"]
    Split --> Wants["30% Wants -> Adjustable 50/50 Split"]
    Split --> Savings["20% Savings -> Auto-Rebalanced Active Goals"]
    Wants --> Fun["Fun Money (Spend Anytime)"]
    Wants --> Bucket["Bucket List Priority Waterfall (7-Day Cool-Off)"]
    Savings --> Goals["ON Goals: Emergency / Sinking / Long-Term / Custom"]
    Goals --> ZeroOn{"All Goals OFF or 100% Full?"}
    ZeroOn -- Yes --> Holding["Unassigned Savings Holding Bucket"]
```

---

## 2. Core Budgeting Mechanics & 4-Pillar Mobile UX

### 2.1 Income, Loans, Deficits & Leftovers
* **Payslip Deductions vs. Manual Bills & Loans vs. Flexible Family Loans:**
  - `salary_deduction` (SSS/Pag-IBIG/GSIS loans) renders on payday as a collapsed Payslip Confirmation Checklist; confirming records a `recurring_payments` row and advances `paid_installments` (`8 of 12 payments left`) without double-deducting from Net Pay.
  - `manual_bill` and `manual_loan` track `billing_frequency` (`monthly | per_payday`), `due_day`, and loan payment countdowns. Smart Due-Date Window auto-checks monthly items in the Payday Wizard and `Today` due strip only when their `due_day` falls inside `[start_date, next_payday_date)` (while `per_payday` checks every cycle).
  - `flexible_loan` (informal loans from loved ones/family) tracks `principal_centavos`, `paid_centavos`, and `priority`. It is excluded from mandatory payday deductions, Deficit Guard, and due reminders, and accepts chunk payments from Payday Leftovers, Extra Income (`allocation_mode = 'flexible_loan'`), direct `+ Pay chunk` (`externalCash | funMoney | savingsGoal`), or the Debt-Freed Snowball card when fixed `manual_loan` balances finish.
* **Cadence & Mid-Cycle Extra Income:** Supports `semi_monthly` (15th & 30th default), `monthly`, `biweekly`, and `weekly`. Side hustles or bonuses attach via `income_entries` (`source_type = 'extra'`) without closing the active cycle (`100% Savings`, `50/30/20`, `Custom`, or `Pay flexible loan` with excess flowing to Savings).
* **Deficit Guard & 4-Way Leftover Engine:**
  - When `bills_and_loans > net_income`, show an explicit shortfall warning (defer a bill or tap a savings goal) and floor the 50/30/20 remainder at `0`.
  - When closing a cycle with leftover `Needs` or `Fun Money`, prompt 1-tap choice: `Sweep to Savings` (default), `Rollover to Next Cycle`, `Start Fresh`, or `Pay flexible loan` (when active family loans exist; caps at remaining balance and sweeps overflow to Savings).

### 2.2 Start-of-Day Daily Spendable Formula
Applies strictly to the `Needs` bucket (`Fun Money` stays isolated):

```text
days_remaining_inclusive = max(1, daysBetween(today_manila, next_payday_date))
needs_available_start_of_day = max(0, needs_budget_centavos - needs_spent_before_today_centavos)
daily_spendable_limit = floor(needs_available_start_of_day / days_remaining_inclusive)
remaining_today = daily_spendable_limit - needs_spent_today_centavos
```

Unspent today increases `needs_available_start_of_day` tomorrow; overspending logs honestly, fires at most 1 alert per day, and auto-recalibrates tomorrow's limit across remaining days.
* **Reconcile Cash on Hand (Manual Balance Reset):** Tapping `Reconcile` on `Today` (or the tune icon on `Fun money`) lets users enter actual cash currently held. If lower than EarnWell shows (missed days of logging), one `Balance Adjustment` expense is inserted backdated to yesterday (`23:59 +08:00`) so today's Daily Spendable recalibrates smoothly across remaining days without falsely triggering today's overspend ring. If higher (surplus or over-logged expense), only that bucket's budget (`needs_budget_centavos` or `fun_budget_centavos`) increases without distorting net income, bills, or savings. Supports live preview, 1-tap `Undo`, and full cloud sync parity with zero schema changes.

### 2.3 Savings Goals (ON/OFF Toggles) & Bucket List
* **Savings Goals:** 3 default types (`emergency` suggesting 3-6 months of `Needs + Bills`, `sinking` with target date per-payday math, `investment` no deadline) plus unlimited `custom` user-named goals. Every goal has an `is_active` ON/OFF toggle and editable `allocation_weight`; toggling OFF or reaching 100% auto-rebalances remaining ON goals. If all goals are OFF or 100% full, savings route to an `Unassigned Savings` holding bucket.
* **Wants & Bucket List (`item` | `travel`):** Adjustable 50/50 Fun Money vs. Bucket List split. Bucket List items fund by priority waterfall, support an optional 7-day cooling-off timer, optional reference URL, and local-only compressed WebP photo (`<= 200 KB`). Marking purchased logs a `bucket_list` expense without double-deducting `Needs` or `Fun Money`.

### 2.4 Offline Rules-Based Quick Entry (Zero AI in V1)
Deterministic local Dart parser (`"jollibee 180"`, `"grab 250"`, `"1.2k groceries"`) backed by self-learning local `keyword_rules`. Always shows an editable **1-Tap Confirm Strip** before saving.

### 2.5 4-Pillar Navigation & 6 Local Notifications
* **Strict Dark Mode (`#09090b` / `#0f172a`)** with optional Light toggle, Clean English UI, and selectable currency (`PHP` default).
* **4 Primary Tabs + Center `(+)` Sheet (Zero Nested Drawers):**
  1. `Today`: Daily Spendable ring, expandable "See the Math" accordion, Fun Money badge, 1-tap `Hide Amounts (••••)` toggle, due-soon bills strip, today's expenses.
  2. `Allocate`: 3-step Payday Wizard, `+ Extra Income` allocator, Manual Bills & Loans tracker, Salary Deductions manager.
  3. `Goals`: Segmented `Savings` (with ON/OFF toggles, live rebalanced weights, Unassigned Savings card) & `Bucket List`.
  4. `Insights`: Active vs. past cycles, Needs/Wants/Savings actual vs. plan bars, top categories, plus Header Gear Icon -> Settings (Currency, Theme, Biometric/PIN via `local_auth`, Notification toggles, Keyword Rules, Local JSON Backup/Restore, Cloud Account & Sync).
  5. Center `(+)`: Quick Entry parser + Confirm Chip + fast amount/category chips.
* **All 6 Local Notifications (`flutter_local_notifications`, `AndroidScheduleMode.inexactAllowWhileIdle`, individually toggleable):**
  1. Bill & loan due reminders (3 days before + due day; auto-canceled on Mark Paid).
  2. Payday morning reminder (`08:00 Asia/Manila`).
  3. Daily overspend warning (debounced max 1/day).
  4. Goal / Bucket List 100% reached alert.
  5. Daily evening check-in (adjustable, default `20:00 Asia/Manila`).
  6. Weekly Sunday summary (adjustable, default `19:00 Asia/Manila`).

---

## 3. Database Schema (11 Normalized Tables) & Sync / REST Contract

Every synced table uses `id TEXT PRIMARY KEY` (UUID v4), `user_id TEXT NOT NULL`, `updated_at`, `server_updated_at`, and `deleted_at` (soft delete). Local mobile `sqflite` adds `sync_status TEXT DEFAULT 'dirty'`; `bucket_list_items.local_image_path` remains local-only.

```mermaid
erDiagram
    USERS ||--o{ RECURRING_ITEMS : defines
    USERS ||--o{ PAYDAY_CYCLES : owns
    USERS ||--o{ SAVINGS_GOALS : tracks
    USERS ||--o{ BUCKET_LIST_ITEMS : plans
    USERS ||--o{ EXPENSES : logs
    USERS ||--o{ KEYWORD_RULES : learns
    PAYDAY_CYCLES ||--o{ INCOME_ENTRIES : receives
    PAYDAY_CYCLES ||--o{ RECURRING_PAYMENTS : settles
    RECURRING_ITEMS ||--o{ RECURRING_PAYMENTS : records
    PAYDAY_CYCLES ||--o{ SAVINGS_TRANSACTIONS : allocates
    SAVINGS_GOALS ||--o{ SAVINGS_TRANSACTIONS : accumulates
    PAYDAY_CYCLES ||--o{ EXPENSES : tracks
    BUCKET_LIST_ITEMS ||--o{ EXPENSES : purchases
```

### Table Summary (1:1 SQLite WAL & Supabase PostgreSQL)
1. **`users`**: `id`, `email` (UNIQUE lowercase), `display_name`, `password_hash`, `token_version` (INT DEFAULT 1), `currency_code` (`'PHP'`), `created_at`, `updated_at`.
2. **`recurring_items`**: `id`, `user_id`, `name`, `item_type` (`salary_deduction | manual_bill | manual_loan | flexible_loan`), `amount_centavos`, `due_day`, `total_installments`, `paid_installments`, `is_active`, `billing_frequency` (`monthly | per_payday | flexible`), `principal_centavos`, `paid_centavos`, `priority`, `updated_at`, `server_updated_at`, `deleted_at`.
3. **`payday_cycles`**: `id`, `user_id`, `cycle_label`, `cadence`, `start_date`, `next_payday_date`, `net_income_centavos`, `bills_reserved_centavos`, `needs_pct`, `wants_pct`, `savings_pct`, `fun_wants_pct`, `needs_budget_centavos`, `fun_budget_centavos`, `bucket_budget_centavos`, `savings_budget_centavos`, `unassigned_savings_centavos`, `rollover_centavos`, `status` (`active | closed`), `updated_at`, `server_updated_at`, `deleted_at`.
4. **`income_entries`**: `id`, `user_id`, `cycle_id` (FK), `title`, `source_type` (`salary | extra`), `amount_centavos`, `allocation_mode` (`standard | savings_only | custom | flexible_loan`), `received_at`, `updated_at`, `server_updated_at`, `deleted_at`.
5. **`recurring_payments`**: `id`, `user_id`, `cycle_id` (FK), `recurring_item_id` (FK), `amount_centavos`, `status` (`paid | deferred`), `paid_at`, `note`, `updated_at`, `server_updated_at`, `deleted_at`.
6. **`savings_goals`**: `id`, `user_id`, `name`, `goal_type` (`emergency | sinking | investment | custom`), `target_centavos`, `current_centavos`, `target_date`, `allocation_weight`, `is_active`, `sort_order`, `updated_at`, `server_updated_at`, `deleted_at`.
7. **`savings_transactions`**: `id`, `user_id`, `goal_id` (FK nullable), `cycle_id` (FK nullable), `tx_type` (`payday_split | sweep | manual_deposit | withdrawal | deficit_cover`), `amount_centavos`, `note`, `tx_date`, `updated_at`, `server_updated_at`, `deleted_at`.
8. **`bucket_list_items`**: `id`, `user_id`, `title`, `item_type` (`item | travel`), `target_centavos`, `funded_centavos`, `priority`, `target_date`, `reference_url`, `local_image_path` (local-only), `cooling_off_until`, `status` (`active | ready | purchased | archived`), `updated_at`, `server_updated_at`, `deleted_at`.
9. **`expenses`**: `id`, `user_id`, `cycle_id` (FK), `bucket_list_item_id` (FK nullable), `bucket` (`needs | fun_money | bucket_list`), `category`, `note`, `amount_centavos`, `spent_at`, `updated_at`, `server_updated_at`, `deleted_at`.
10. **`keyword_rules`**: `id`, `user_id`, `keyword`, `bucket` (`needs | fun_money`), `category`, `hit_count`, `updated_at`, `server_updated_at`, `deleted_at`.
11. **`telemetry_logs`**: `id`, `user_id` (nullable), `source` (`mobile | backend`), `level`, `code`, `message`, `metadata_json`, `created_at`.

### Offline Claim, Sync & REST Contract
* **Offline-to-Cloud Claim:** Unauthenticated local records use `user_id = 'local_owner'`. On first sign-in or registration, a single local SQLite transaction rewrites all `local_owner` rows to the authenticated `user_id` and marks them `sync_status = 'dirty'`.
* **Topological Single-Transaction `POST /api/sync`:** Upserts parent tables strictly before child tables (`recurring_items -> payday_cycles -> savings_goals -> bucket_list_items -> keyword_rules -> income_entries -> recurring_payments -> savings_transactions -> expenses`) and returns deltas with `server_updated_at >= since`. Authoritative savings/bucket balances update atomically with their transaction rows.
* **REST Endpoints:** `GET /api/system/health`, `POST /api/telemetry/report`, `GET /api/auth/config`, `POST /api/auth/register`, `POST /api/auth/login`, `GET /api/auth/me`, `POST /api/sync`.

---

## 4. Tech Stack, Security, Hardware Guardrails & V1/V2 Scope

| Layer | Technology | Rationale |
| :--- | :--- | :--- |
| **Mobile Client** | Flutter + Dart (`D:\flutter`, `minSdk 26`, `targetSdk 35/36`) | Native dark UI, offline speed, Play Store-ready foundation |
| **Local Storage & Security** | `sqflite`, `flutter_local_notifications`, `local_auth`, `flutter_secure_storage`, `flutter_image_compress` | Offline source of truth, Play-safe reminders (`inexactAllowWhileIdle`), Biometric/PIN lock, JWT storage, local <=200 KB WebP |
| **Backend API & DB (DIP)** | Node.js v24 + Express (Vercel Hobby, dev `3011` / test `3111`) + `sqliteAdapter` / `postgresAdapter` (Supabase) | Zero-RAM isolated E2E tests on SQLite WAL with Supabase Postgres production parity |
| **CI/CD** | GitHub Actions (`.github/workflows/ci.yml`) | Automated `flutter analyze`, `flutter test`, backend E2E, and off-Git signed APK builds |

### Non-Negotiable Security & Hardware Guardrails
* **7 Doors of AppSec:** `app.set('trust proxy', 1)`, Zod `stripUnknown` on all payloads, bcrypt + 90-day JWT with global `TOKEN_VERSION` and user `token_version`, optional `INVITE_CODE` lock during solo V1 testing, rate limiters (`auth` 10/5m, `api` 200/m, `sync` 60/m), Supabase RLS locked to `user_id`, zero client secret leaks.
* **8 GB RAM / i3-8145U Guardrails:** Drive D only; no Android Emulator or Docker Desktop; `kotlin.incremental=false` and `org.gradle.jvmargs=-Xmx1536m` in `android/gradle.properties`; `databaseFactory = databaseFactoryFfiNoIsolate` in Flutter tests; `adb -a nodaemon server` for USB debugging on Infinix GT 20 Pro; explicit `vercel.json` API rewrites preventing Express preset root HTTP 500.

### Explicit V1 Exclusions & V2+ Freemium Monetization Blueprint
* **Excluded from V1 (YAGNI):** Zero AI/OmniRoute calls, zero Cash/GCash/Maya/BDO wallets or SMS auto-import, zero billing/AdMob SDKs, zero Tagalog translation tables, zero cloud photo uploads, and zero 12-page drawer clutter.
* **V2+ Monetization Target (Zero Billing Code in V1):**
  - **Free Tier:** Full offline core (Payday 50/30/20 + Daily Spendable, Bills/Loans, up to 3 Savings Goals & 5 Bucket List items, local notifications, manual JSON backup).
  - **EarnWell Pro (`PHP 99/mo`, `PHP 699/yr`, or `Lifetime` via Google Play Billing / RevenueCat):** Cloud Multi-Device Sync (+ Brevo Email OTP multi-user auth), Unlimited Savings & Bucket List goals, Light Wallets + SMS/Notification Auto-Import, OmniRoute AI Receipt Scan & Insights, PDF/CSV Reports, and Bilingual EN/TL pack.

---

## 5. Implementation Roadmap & Session Checkpoint

### Current Checkpoint
| Field | Value |
| :--- | :--- |
| **Current Phase** | Phase 6 - Audit, Deploy & Signed Release (Next) |
| **Last Completed** | Phase 5 Complete: Added `http` and `flutter_secure_storage` (`EncryptedSharedPreferences`) behind DIP `SecureStorageGateway`, `EarnWellApiClient` with `includeAuth` 401 session-revocation guard, active-owner scoping (`defaultUserId`) + `countDirtyRows()` across `BudgetRepository`, topological 9-table delta `SyncEngine` (bounded exponential backoff `500/1500/3500ms` + jitter + `Retry-After` cap, strips `sync_status`/`local_image_path` outbound, preserves local `local_image_path` inbound, keeps newer in-flight local dirty edits, resolves `keyword_rules` collisions, best-effort telemetry), `EarnWellController` cloud auth & `local_owner -> user_id` claim flow, live Settings Cloud Account & Sync UI (`_CloudSyncCard` + `_CloudAuthSheet`), `mobile/test/phase5_sync_test.dart`, live Dart-to-Express 9-table round-trip on port `3111`, and debug APK (`102.24 MB`) verified live on Infinix GT 20 Pro (`1207025466014691`, PID `21497`). |
| **Test Pass Rate** | 56 / 56 Flutter Tests + 8 / 8 Backend E2E & Security Tests (port 3111) + Live Dart-to-Express 9-Table Round-Trip \| 0 Analyze Issues \| 100% Vault Audit |
| **Active Ports** | Backend Dev: `3011` \| Isolated Test: `3111` |
| **Blockers** | None |

### Milestone Checklist
- [x] **Phase 0 (Planning & Reality Check):** `implementation_plan.md` v1.1 locked, Living Spec (`EarnWell.md`) created, `Projects Index.md` updated, and `.axiom/docs/PROJECT_SPEC.md` refreshed.
- [x] **Phase 1 (Foundation & Scaffold):** `git init` (`main`), `.gitignore`, `mobile/` Flutter scaffold (`com.axiom.earnwell`), `kotlin.incremental=false`, Dark Mode tokens (`#09090b`), `sqflite` v1 schema, and `.github/workflows/ci.yml`. *(Verified: 0 analyze issues, 8/8 Flutter tests)*
- [x] **Phase 2 (Pure Dart Financial Engine):** Centavo Payday Allocator, Payslip vs. Manual Bills/Loans, Deficit Guard, 3-Way Leftover Engine, Start-of-Day Daily Spendable, Savings Auto-Rebalancer (`Unassigned Savings` fallback), Bucket List Priority Waterfall, Offline Quick Entry Parser (`keyword_rules`), offline ACID `BudgetRepository`, and 100% passing unit + SQLite integration tests (`databaseFactoryFfiNoIsolate`). *(Verified: 0 analyze issues, 25/25 total Flutter tests)*
- [x] **Phase 3 (4-Pillar UI & Usable Offline APK):** Fast Onboarding, 4 bottom tabs (`Today`, `Allocate`, `Goals`, `Insights`), Center `(+)` sheet, `Hide Amounts`, Biometric/PIN lock (`Stack` overlay over full Navigator), all 6 local notifications (`inexactAllowWhileIdle`), XOS battery check, Local JSON Backup/Restore, Smart Monthly Window + Flexible Family Loans (SQLite v2), and live USB `adb` verification on Infinix GT 20 Pro. *(Verified: 0 analyze issues, 46/46 Flutter tests)*
- [x] **Phase 4 (Cloud Backend & Sync API):** `backend/` Express API with DIP `sqliteAdapter` (Node 24 `node:sqlite`, dev `3011` / test `3111`) and `postgresAdapter` (Supabase pooler `6543`), `users` auth + `INVITE_CODE` guard, `POST /api/sync`, `/api/system/health`, `/api/telemetry/report`, Supabase RLS `schema_v2.sql`, `vercel.json` routing, CI `backend-verify` job, and 100% E2E security pass rate on port `3111`. *(Verified: 8/8 backend E2E tests, live port 3011 health probe)*
- [x] **Phase 5 (Mobile-to-Cloud Sync Wiring):** `flutter_secure_storage`, Settings Login/Register, first-login `local_owner -> user_id` claim transaction, exponential backoff sync runner, and client telemetry reporting. *(Verified: 0 analyze issues, 50/50 Flutter tests, 8/8 backend E2E tests, live Dart-to-Express 9-table round-trip on port 3111, 102.24 MB debug APK on Infinix GT 20 Pro PID 21497)*
- [ ] **Phase 6 (Audit, Deploy & Signed Release):** 10-gate `/audit`, Supabase + Vercel Hobby deploy (`vercel.json` routing), off-Git Release Keystore + CI green signed APK live on Infinix GT 20 Pro, and Obsidian Phase 5 sync.

---

## 6. Related Notes
- [[01 Projects/Projects Index|Projects Hub]]
- [[03 Resources/AI-Native Development Blueprint|AI-Native Development Blueprint]]
- [[03 Resources/Hardware & Tech Stack Strategy|Hardware & Tech Stack Strategy]]
- [[01 Projects/AxiomTask|AxiomTask]]
- [[Templates/Architectural Decision Record (ADR) Template|ADRs]]
