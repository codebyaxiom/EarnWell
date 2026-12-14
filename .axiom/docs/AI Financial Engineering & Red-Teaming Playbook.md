---
type: resource-guide
category: ai-agents
applies_to: [web, backend, ai-python]
when_to_read: "When building AI parsers, entity matching, financial ledgers, or adversarial test harnesses"
title: AI Financial Engineering & Red-Teaming Playbook
tags: [ai, agents, fin-tech, guardrails, red-teaming, prompt-engineering, budgetph]
created: 2026-08-31
updated: 2026-12-13
---

# AI Financial Engineering & Red-Teaming Playbook

A definitive blueprint for developing robust, hallucination-free, and loop-hole resistant AI Financial Assistants, based on empirical red-teaming and production stress testing.

---

## 1. The 8 Critical Financial Vulnerabilities & Fixes

| # | Vulnerability / Loophole | Root Cause | Systemic Impact if Unchecked | Solution Architecture |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **Entity Resolution Inversion** | Generic category synonyms searched before exact bill names. | Payments intended for specific bills (e.g. `PLDT Fiber`) recorded on generic bills (e.g. `Internet / Wifi`), causing false overdue notices. | **3-Tier Matcher**: Exact Name ➔ Substring Containment ➔ Synonym Fallback. |
| **2** | **Daily Allowance Under-Allocation** | Summing daily baon (₱150) as a 1-time lump sum instead of cycle total. | Users overspend spendable daily limits by thousands of pesos, triggering severe budget deficits. | **Cycle-Length Multiplier**: Normalize `daily * cycle_days` (15 for semi-monthly, 30 for monthly). |
| **3** | **Month-End Date Rollover (Day 31)** | JS `new Date(year, month, 31)` on 30-day months rolls into the 1st of next month. | End-of-month bills due on Sept 30 evaluate due date as Oct 1, corrupting overdue alerts. | **Clamped Due Day**: `Math.min(dueDay, daysInMonth)`. |
| **4** | **Pautang (Lent Money) Expense Double-Deduction** | Natural language like *"Nagbigay ako ng ₱1,000 pautang"* triggering `log_expense`. | Deducts lent money from spendable cash twice (as expense and as unavailable cash). | **Strict Asset Disambiguation**: Lent money is logged strictly as a Receivable Asset (`they_owe`). |
| **5** | **Impulse Want Misclassification** | Future/conditional desires (*"Gusto ko bumili ng X"*) logged as immediate expenses. | Distorts daily spendable balances before purchases actually take place. | **Wishlist Delay Buffer**: Future wants route to Wishlist; only past purchases route to Expenses. |
| **6** | **Advance Months Over-Deduction** | Non-integer advance payments shifting installment end dates behind current month. | Prematurely closes active loans before remaining balances reach ₱0. | **Installment Cap**: Cap months covered by remaining active balance. |
| **7** | **Zero-Balance Singil Demand Letters** | Generating collection reminder templates on ₱0 settled or forgiven debts. | Confusion and awkward interactions demanding ₱0 from debtors. | **Settlement Guard**: Early-return confirmation when `balance <= 0`. |
| **8** | **Static Living Expense Fallback** | Hardcoded ₱15,000 emergency fund benchmark when user has ₱0 recorded bills. | Inaccurate emergency fund targets for high or low income users. | **Dynamic Baseline**: Derive from `user.salary_amount * 0.5` or recorded bills. |

---

## 2. Conversational Intent Disambiguation Matrix

```mermaid
flowchart TD
    UserQuery["User Conversational Prompt"]
    
    UserQuery -->|"Pinautang ko si Pareng Noel ng ₱1,500"| UtangAsset["🟢 Receivable Asset (they_owe)<br/>add_obligation_or_debt"]
    UserQuery -->|"May utang ako kay Mareng Tessie"| UtangLiability["🔴 Payable Obligation (i_owe)<br/>add_obligation_or_debt"]
    UserQuery -->|"Bumili ako ng kape kanina ₱180"| ExpenseReal["☕ Immediate Expense<br/>log_expense"]
    UserQuery -->|"Gusto ko bumili ng headphones ₱3,000"| WishlistDelay["🛍️ Wishlist Delay Buffer<br/>add_to_wishlist"]
    UserQuery -->|"Kalahati muna sa Meralco ₱1,500"| PartialPay["⚡ Partial Bill Payment<br/>mark_bill_paid (partially_paid)"]
    UserQuery -->|"Pinatawad na yung utang"| DebtWaiver["🎉 Debt Forgiveness<br/>waive_or_forgive_debt (₱0 balance)"]
```

---

## 3. Reusable Defensive Patterns for Future Agent Projects

1. **Deterministic Grounding First:**
   - Always inject complete relational state (snapshot) into the LLM context rather than relying on LLM memory.
2. **Double-Entry Reconciliation:**
   - When modifying debts, sync both the primary obligation table and the granular transaction ledger (`utang_payments`).
3. **Automated Red-Teaming CI Harness:**
   - Maintain an automated test script (`audit_redteam_full_system.js`) that runs adversarial tests against live APIs before feature release.
