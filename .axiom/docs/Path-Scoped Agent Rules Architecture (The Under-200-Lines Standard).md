---
type: resource-guide
category: ai-agents
applies_to: [all]
when_to_read: "When authoring or refactoring CLAUDE.md, GEMINI.md, .cursor/rules, or .agents/rules"
title: Path-Scoped Agent Rules Architecture  -  The Under-200-Lines Standard
created: 2026-11-21
updated: 2026-11-22
tags:
  - ai-agents
  - claude-code
  - antigravity
  - cursor
  - context-optimization
  - token-efficiency
---

# 🥋 Path-Scoped Agent Rules Architecture: The Under-200-Lines Standard

> **Core Philosophy:** Shoving 300+ lines of monolithic instructions into a single `CLAUDE.md` or `GEMINI.md` burns valuable context window tokens on every turn, pollutes the model's working memory with irrelevant rules, and triggers context rot. The professional "Blue Belt" standard is keeping root anchors under 150 lines and scoping specialized rules to exact directory paths.

---

## 🗺️ Architectural Comparison: Monolith vs. Path-Scoped Rules

```mermaid
flowchart TD
    subgraph WhiteBelt["White Belt: Monolithic CLAUDE.md (300+ Lines)"]
        Mono["Single Monster Root File\n(Burns 2,000+ tokens on EVERY turn)"]
        Mono --> AllTurns["Loaded on CSS tweaks, SQL fixes, README updates alike"]
    end

    subgraph BlueBelt["Blue Belt: Modular Path-Scoped Rules (<150 Lines Root)"]
        RootAnchor["Root Anchor (<120 Lines)\n- Project Vision\n- Role Hierarchy\n- Spec Links & Core Scripts"]
        
        RuleBackend[".claude/rules/backend-security.md\npaths: ['backend/**', 'server/**']"]
        RuleFrontend[".claude/rules/frontend-ux.md\npaths: ['frontend/**', 'src/**']"]
        RuleCI[".claude/rules/ci-devops.md\npaths: ['.github/**', 'scripts/**']"]
        
        RootAnchor --> RuleBackend
        RootAnchor --> RuleFrontend
        RootAnchor --> RuleCI
    end
```

---

## ⚡ 1. Why Monolithic Rule Files Harm Development
1. **Context Bloat & Token Inefficiency:** When a developer edits a CSS button or Tailwind class in `frontend/src/index.css`, loading 150 lines of database connection pooling ceilings, SQL injection defense, and PM2 reload commands wastes tokens and slows down model inference.
2. **Instruction Confusion:** Feeding contradictory or unrelated instructions simultaneously increases the likelihood of model hallucination or partial compliance.
3. **Official Anthropic Target:** Claude Code documentation specifically advises keeping memory and rule files **under 200 lines**.

---

## 🛠️ 2. The Multi-Tool Implementation Matrix

Different AI coding environments implement path-scoped rules through specific directory conventions:

| Tool | Scoping Mechanism | Syntax / Format | Loading Trigger |
| :--- | :--- | :--- | :--- |
| **Claude Code** | `.claude/rules/<name>.md` | YAML Frontmatter:<br>`paths: ["backend/**"]` | Only loads into context when Claude touches or edits a file matching the glob pattern. |
| **Cursor** | `.cursor/rules/<name>.mdc` | Frontmatter:<br>`globs: "backend/**"` | Automatically attaches rule to prompt when active file matches glob. |
| **Antigravity** | `.agents/rules/<name>.md` or `.gemini/config/rules/` | Frontmatter:<br>`globs: ["backend/**"]` | Automatically attaches rule when working within target path scope. |
| **Codex** | Per-directory `AGENTS.md` | Nested markdown files in subdirectories (`backend/AGENTS.md`) | Closer directory files override and append to root instructions. |

---

## 🏗️ 3. The Standard Axiom Project Rule Hierarchy

Whenever a project is scaffolded using `init_project_anchor.ps1`, it establishes this clean hierarchy:

### Tier 1: Lean Root Anchor (`CLAUDE.md` / `GEMINI.md`  -  <120 Lines)
* Identity and role hierarchy (Jerald = System Architect, AI = Senior Implementer).
* Link to Obsidian Master Spec (`D:\Axiom_Vault\01 Projects\<Project>.md`).
* Core run/build/test scripts.
* General engineering constraints (5-Phase Framework, no vibe coding).

### Tier 2: Path-Scoped Rules (`.claude/rules/` and `.cursor/rules/`)
1. **`backend-security.md` (Scoped to `backend/**`, `server/**`, `api/**`):**
   * The 7 Doors of AppSec (Zero-trust client invariants).
   * Dependency Inversion Principle (database repositories, swappable SMS/AI providers).
   * YAGNI discipline (no speculative schema columns).
   * Synthetic health check contract (`GET /api/system/health`).
2. **`frontend-ux.md` (Scoped to `frontend/**`, `client/**`, `src/**`):**
   * Anti-AI-Veneer & Humanized UX copy (assertive technical English, no clichés).
   * Strict dark mode design system (`#09090b` / `#0f172a`).
   * Tactile micro-interactions (`active:scale-95`).
   * Client-side error telemetry interception (`POST /api/telemetry/report`).
   * Production source map quarantine (`build: { sourcemap: false }`).
   * Exponential backoff on API calls (`withExponentialBackoff`).
3. **`capstone-paper-docs.md` (Scoped to `docs/**`, `paper/**`, `manuscript/**`, `research/**`, `reports/**`, `README.md`):**
   * Code-to-Paper synchronization (ADRs, ERD, Scope exclusions, SDLC vs. Research Method).
   * 5-point zero-hallucination RRL citation verification gate and thematic APA 7 synthesis.
   * 5-artifact system documentation checklist (Overview, Roles, Requirements/Install, Manual, Technical Design).
   * Empirical test logging (Expected vs. Actual Pass/Fail), Chapter 4 result interpretation, and prospective proposal tense discipline.

---

## 🎯 4. Tangible Flow Improvements Across Projects
* **AttendProof & BudgetPH:** Backend routes stay 100% focused on security, schema filtering, and RLS, while frontend components stay locked to accessibility, affirmative feedback, and performance.
* **Token Savings:** Saves an estimated 1,500 to 2,500 prompt tokens per turn on focused tasks, keeping conversation memory crisp and responsive.
