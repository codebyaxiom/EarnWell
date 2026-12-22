---
type: resource-guide
category: ai-agents
applies_to: [all]
when_to_read: "When managing large codebases, context budgets, or multi-step AI edits"
title: Fast Execution & AI Token Conservation SOP
created: 2026-09-07
tags:
  - ai
  - token-saving
  - optimization
  - workflow
  - productivity
  - omniroute
updated: 2026-12-20
---

# ⚡ Fast Execution & AI Token Conservation SOP (Standard Operating Procedure)

> [!important] Core Objective
> Maximize coding speed and eliminate token waste. Keep interactions lean, avoid unnecessary background loops, and preserve free-tier quotas through disciplined execution.

---

## 🛑 1. Why Tokens Were Wasted in Setup (Lessons Learned)

| Inefficient Pattern | What Happened | The 10x Faster Way |
| :--- | :--- | :--- |
| **`npm install -g` with native builds** | npm tried to compile native C++ binaries from source on Windows, blocking scripts and creating loops. | **Direct Binary First:** Always download official `.exe` / `.msi` releases. Takes 30 seconds vs 15 minutes of compiling. |
| **GUI-based form configuration** | Manually navigating multi-field web modals and searching 350+ providers. | **Direct DB Injection:** Inject configs straight into SQLite or JSON in 1 second via script. |
| **Background Task Polling** | Running repeated `Start-Sleep` loops in agent turns eating context tokens. | **Synchronous / Event-Driven:** Check once or execute synchronously. Never leave passive polling tasks running. |
| **"Extra High" Effort on Simple Prompts** | Asking a simple question while reasoning budget was set to Max. | **Effort Scaling:** Keep Effort on **Medium**; only use **Max** for complex multi-file architectural bugs. |

---

## 🎯 2. The 7 Golden Rules for Developer & AI Pair Programming

### Rule 1: Binary First, Never Build Source on Windows
When installing tools (OmniRoute, CLI agents, dev packages), always check for pre-compiled GitHub releases (`.exe`, `.zip`) before trying `npm install -g` or `cargo build`.

### Rule 2: Database / Config Injection over UI Clicking
Do not waste time clicking through web dashboards for settings that are stored in local SQLite or JSON:
* OmniRoute DB: `%APPDATA%\OmniRoute\storage.sqlite`
* VS Code / Cursor Settings: `%APPDATA%\Code\User\settings.json`
* Environment Variables: `[Environment]::SetEnvironmentVariable(..., "User")`

### Rule 3: Keep the Claude Code Effort Dial on "Medium" or "High"
* **Low/Medium:** Quick edits, function additions, explanations, CSS fixes (Burns ~500 tokens).
* **High:** Multi-file features, refactoring, writing new modules (Burns ~2,000 tokens).
* **Extra High / Max:** Deep race-condition debugging, complex algorithm design (Burns 10,000+ tokens).

### Rule 4: Shield Heavy Directories with `.claudeignore`
Ensure every repository and your Obsidian vault has a strict ignore file:
```text
node_modules/
dist/
build/
.git/
.obsidian/
*.log
*.canvas
*.sqlite
```
*Preventing Claude from reading `node_modules` saves up to 100,000 tokens per search!*

### Rule 5: Keep RTK (Reduction Tool Kit) Active
* RTK filters boilerplate git diffs, build outputs, and repeated directory trees before sending them upstream.
* Cuts terminal output tokens by **70% to 85%**.
* Verified active globally: `rtk hook claude` registered in `.claude/settings.json`.

### Rule 6: Use the Custom Combos Waterfall
Always use your pre-configured combos instead of individual models:
* **`auto`**: Dynamic multi-provider pool.
* **`free-coder`**: Priority cascade:
  1. `Gemini 2.5 Pro` (Smartest logic)
  2. `Gemini 2.5 Flash` (Fast fallback)
  3. `Groq Llama-3.3-70b` (Instant 400 tok/s speed)
  4. `NVIDIA Nemotron 70B` (Code syntax)
  5. `xAI Grok-3 mini` (Rapid fixes)
  6. `OpenRouter Free` (Safety net)

### Rule 7: Zero Zombie Background Tasks
After any development session, verify no background watchers or hung node processes are consuming CPU or tokens:
```powershell
Get-Process | Where-Object { $_.Name -match 'python|node|rtk' }
```

### Rule 8: Curated Skill Hygiene ("Stop Installing Every Skill")
Never install bloated 100+ skill packs indiscriminately (they bloat system prompts and slow every agent turn). Add **one vetted skill at a time** and keep a lean, curated set organized across focused domains: **Code**, **Research**, **Tokens**, **Design**, and **Writing & Video**.

### Rule 9: One Home Per Fact & Graph-First / Index-First Routing
Never dump an entire vault or raw codebase into chat (degrades accuracy and wastes quota). Enforce *"One home per fact"* so routing (`VAULT_MAP.md`, `.axiom/INDEX.md`), history (`Vault Changelog.md`), and playbooks (`03 Resources/`) never absorb each other.
* **Vault docs:** Check `VAULT_MAP.md` or `.axiom/INDEX.md` first and open only 1-2 matching `.md` files.
* **Codebases (Graph-First Ladder):** When `.graphify/graph.json` exists, run `graphify summary --graph .graphify/graph.json` -> `graphify query "<terms>" --budget 1500` -> `graphify path`/`explain` -> `minimal-context`/`review-analysis` -> targeted `StartLine`/`EndLine` reads of cited `source_file` lines. **NEVER read raw `.graphify/graph.json` directly** (e.g., `Budget_PH` is 554 KB / ~140k tokens).
* **Full Reference:** [[03 Resources/Graphify Codebase Knowledge Graph & Token Conservation Guide|Graphify Codebase Knowledge Graph & Token Conservation Guide]].

---

## 🛠️ Quick Reference Cheat Sheet

```
┌─────────────────────────────────────────────────────────────┐
│                      DAILY CODING SOP                       │
├─────────────────────────┬───────────────────────────────────┤
│ Active Gateway          │ http://localhost:20128/v1         │
│ Preferred Model         │ free-coder  OR  auto              │
│ Claude Code Mode        │ Edit automatically  OR  Plan      │
│ Effort Budget           │ Medium (Default)                  │
│ Token Compression       │ RTK + Caveman (Active)            │
│ Codebase Navigation     │ Graphify AST + query --budget 1500│
│ Sensitive Vault Defense │ D:\Axiom_Vault\.claudeignore     │
└─────────────────────────┴───────────────────────────────────┘
```
