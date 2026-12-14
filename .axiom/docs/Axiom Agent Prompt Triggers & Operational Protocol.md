---
type: resource-guide
category: ai-agents
applies_to: [all]
when_to_read: "When invoking /audit, /anchor, zero-trust tests, or exponential backoff retries"
title: Axiom Agent Prompt Triggers & Operational Protocol
created: 2026-10-08
updated: 2026-10-08
tags:
  - prompts
  - ai-agents
  - operating-standards
  - audit
  - workflows
---

# 🤖 Axiom Agent Prompt Triggers & Operational Protocol

> **Canonical Command Reference:** Standardized intent-to-prompt mappings designed to align any AI agent (Antigravity, Claude Code, Cursor, Trae, Google Jules) with the Axiom 3-Pillar Governance Framework, Obsidian Master Specs, and Pre-Launch Adversarial AI Audits.

---

## ⚡ Master Intent-to-Prompt Mapping

| Intent | Prompt to Type | Agent Execution Protocol |
| :--- | :--- | :--- |
| **Audit an open project** | `/audit` | Triggers the 6-gate pre-launch adversarial audit: git hygiene/secrets, reverse proxy trust (`trust proxy 1`), rate limiters, backend dry-run, 100% test assertion pass rate, and frontend production build. |
| **Audit a specific project by name** | `/audit <project-name>` | Targets the designated repository in `D:\Projects\web_projects\<project-name>` and executes the 6-gate audit protocol with an empirical scorecard. |
| **Check security & client trust** | `"Run an adversarial zero-trust audit on this app."` | Executes adversarial spoofing, replay protection tests, unauthenticated route probing, and photo hash diversity checks. |
| **Make an agent aware of vault rules** | `"Anchor this project to its Obsidian master spec."` | Instructs the agent to read `D:\Axiom_Vault\01 Projects\<Project>.md`, `D:\Axiom_Vault\VAULT_RULES.md`, and `Developer Profile.md` before writing code or proposing architectural alterations. |
| **Add retry & backoff logic** | `"Implement exponential backoff for our API calls with user UI feedback."` | Adds defensive exponential retry loops with jitter for network/AI calls, paired with non-intrusive UI status feedback (toast/banner indicator) rather than unhandled exceptions. |

---

## 🛡️ Operational Directives Behind the Prompts

### 1. Pre-Launch Adversarial Audit (`/audit` & `/audit <project-name>`)
* **Reference Skill:** `audit` (located at `C:\Users\Axiom's\.gemini\config\skills\audit\SKILL.md`).
* **Enforcement:** Enforces the 6 Gates before any branch is merged into `main` or deployed to Vercel/production:
  1. **Gate 1:** Git Hygiene & Secret Leaks (`.env`, database files untracked).
  2. **Gate 2:** Reverse Proxy & Network Discipline (`app.set('trust proxy', 1)`).
  3. **Gate 3:** Rate Limiting & DoS Defense (`express-rate-limit` on auth, token buckets on LLMs).
  4. **Gate 4:** Backend Dry-Run & Runtime Initialization (`node -e "require('./app')"`).
  5. **Gate 5:** Automated Test Suite (100% assertion pass rate).
  6. **Gate 6:** Production Frontend Build (`npm run build` with 0 errors).

### 2. Adversarial Zero-Trust Audit
* **Purpose:** Proves resilience against spoofing, session hijacking, replay attacks, and token tampering before malicious actors or live users find them.
* **Empirical Standard:** Must generate an automated penetration test script (e.g. `test_adversarial_spoofing.js`) testing at least 30 attack trials across replay, timing, role escalation, and boundary checks.

### 3. Anchoring to Obsidian Master Spec
* **Purpose:** Eliminates "vibe coding" and agent hallucination.
* **Protocol:** Forces the agent to ground itself in the living spec at `D:\Axiom_Vault\01 Projects/<Project>.md`, inspect database schemas, verify current phase status, and obey Jerald's developer profile.

### 4. Exponential Backoff with User UI Feedback
* **Purpose:** Shields the app from network dropouts and cloud API rate limits (HTTP 429) while preventing silent user confusion.
* **Standard:**
  - Formula: $t_{\text{wait}} = \min(t_{\max}, t_{\text{base}} \times 2^{\text{attempt}} + \text{jitter})$.
  - Visual Feedback: Surface friendly transient UI feedback (*"Reconnecting... retry 2 of 3"*) rather than crashing or freezing.

---

## 🔗 Related Resources
* [[VAULT_RULES|3-Pillar Governance Framework]]
* [[02 Areas/Developer Profile|Jerald C. Palecpec Developer Profile]]
* [[03 Resources/AI-Native Development Blueprint|AI-Native Development Blueprint]]
* [[03 Resources/Google Jules Autonomous Agent & CLI Playbook|Google Jules Autonomous Agent & CLI Playbook]]
* [[04 Archives/Jules Autonomous Missions|Jules Autonomous Missions Archive Hub]]
