---
type: resource-guide
category: ai-agents
applies_to: [all]
when_to_read: "When exploring an unfamiliar codebase, tracing call chains, reviewing PR blast radius, or cutting token usage with .graphify/graph.json"
title: "Graphify Codebase Knowledge Graph & Token Conservation Guide"
created: 2026-12-20
updated: 2026-12-20
tags:
  - graphify
  - token-saving
  - knowledge-graph
  - ai-agents
  - codebase-navigation
---

# Graphify Codebase Knowledge Graph & Token Conservation Guide

> [!important] Core Objective
> Cut agent exploration tokens by querying a local **zero-LLM Tree-sitter AST graph** (`.graphify/graph.json`) instead of broad `grep` sweeps or reading full source files upfront.

---

## 1. Zero-LLM Build & Auto-Refresh

Always build code graphs with `--no-description --no-label` so indexing runs strictly via local Tree-sitter AST parsing (zero API calls, zero quota spend).

```powershell
# Initial build or manual refresh (zero LLM calls)
graphify update --no-description --no-label .

# Install git post-commit hook so graph stays fresh automatically
graphify hook install

# Check hook status
graphify hook status
```

### Mandatory `.gitignore` Entry
Never commit generated graph artifacts or caches. Ensure every project `.gitignore` includes:

```text
.graphify/
```

Especially never commit `.graphify/cache/`, `branch.json`, `worktree.json`, or `needs_update`.

---

## 2. Token-Saving Query Ladder

Follow this exact escalation order when answering codebase questions or scoping edits:

| Step | Command | Purpose |
| :--- | :--- | :--- |
| 1. Orient | `graphify summary --graph .graphify/graph.json` | High-level god nodes, communities, and structure |
| 2. Search | `graphify query "<terms>" --budget 1500` | Token-capped subgraph for the feature or symbol |
| 3. Trace | `graphify path <source> <target>` | Shortest dependency / call chain between nodes |
| 4. Inspect Node | `graphify explain <node>` | Direct callers, callees, and `source_file` location |
| 5. Task / PR Scope | `graphify minimal-context` / `graphify review-analysis` | Smallest edit context or change blast radius |
| 6. Read Code | Targeted line-range read (`StartLine`/`EndLine`) | Open only the exact `source_file` lines cited by Graphify |

Optional measurement: run `graphify benchmark` to compare graph-guided token usage against raw file reads.

---

## 3. Anti-Patterns (Hard Bans)

- **NEVER read raw `.graphify/graph.json` directly into chat/context.** Large repos produce huge graphs (e.g., `Budget_PH` is 554 KB / ~140k tokens).
- **NEVER run `--mode deep`, `--label`, or `--describe` on code-only repos unless explicitly requested.** Those invoke LLM calls and burn quota.
- **NEVER leave `graphify watch` running in the background** on an 8 GB RAM laptop. Rely on git post-commit hooks (`graphify hook install`) and one-shot `graphify update --no-description --no-label .`.
- **NEVER commit `.graphify/cache/`, `branch.json`, `worktree.json`, or `needs_update`.**

---

## 4. Flutter / Dart Coverage Note

`@sentropic/graphify` bundles Tree-sitter grammars for JS/TS, Python, PHP, Java, Kotlin, C/C++, C#, Go, Rust, Ruby, and Lua, **not Dart**.

- For Flutter repos (`AxiomTask`, `CANERX`, `EarnWell`), use Graphify for `backend/` and `android/` code.
- For `mobile/lib/*.dart`, fall back to targeted `grep`/ripgrep and bounded line reads.

---

## 5. Automation & Batch Sync

- **Single project:** `/anchor` (`03 Resources/init_project_anchor.ps1`) automatically runs zero-LLM `graphify update --no-description --no-label .`, adds `.graphify/` to `.gitignore`, and installs the git post-commit hook when supported source files exist (pass `-SkipGraphify` to bypass).
- **Batch across all vault projects:**

```powershell
# Preview status without touching any repo
powershell -ExecutionPolicy Bypass -File "D:\Axiom_Vault\03 Resources\sync_project_graphify.ps1" -All -DryRun

# Sync all local project repos discovered from 01 Projects/*.md
powershell -ExecutionPolicy Bypass -File "D:\Axiom_Vault\03 Resources\sync_project_graphify.ps1" -All
```

---

## 6. Related Standards

- [[03 Resources/Fast Execution & AI Token Conservation SOP|Fast Execution & AI Token Conservation SOP]]
- [[VAULT_RULES|VAULT_RULES (Rule 15: Graph-First Codebase Navigation)]]
- [[VAULT_MAP|VAULT_MAP (AI-First Second Brain Router)]]
