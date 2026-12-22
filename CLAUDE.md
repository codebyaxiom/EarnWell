# Project Agent Anchor: EarnWell

> **Profile:** `mobile` | **Obsidian Master Spec:** `D:\Axiom_Vault\01 Projects\EarnWell.md` (mirrored locally at `.axiom/docs/PROJECT_SPEC.md`)
> Use this file as your concise operating contract (`<100 lines`). Do NOT read `.axiom/docs/` upfront.

---

## 1. Role Hierarchy & Non-Negotiables
- **Jerald (`codebyaxiom`):** System Architect & Decision Maker. **AI Agent:** Senior Implementer.
- **Developer Standards:** Strict Dark Mode (`#09090b` / `#0f172a`), workspaces strictly on Drive `D:\` (never `C:\`), clean professional English, and **ZERO em dashes (`U+2014`)**.
- **No Unilateral Architecture Shifts:** Confirm DB schema, endpoints, and scope in `PROJECT_SPEC.md` before building.

---

## 2. Local On-Demand Knowledge Bundle (Lazy-Read Rule)
All Obsidian playbooks and stack lessons relevant to this project are ALREADY bundled locally inside `.axiom/docs/`. You do **NOT** need to ask Jerald to read Obsidian, and you must **NOT** load `.axiom/docs/` all at once on every turn.

- **When to check `.axiom/INDEX.md`:** Before starting a specialized subtask (auth/API security, UI polish, mobile/Flutter builds, deployment/Docker/Vercel, transactional email, compliance, AI/OmniRoute gateway, or capstone writing).
- **How to read:** Open `.axiom/INDEX.md` (tiny subtask lookup table) and read **ONLY the 1 to 2 matching `.md` files** inside `.axiom/docs/`.
- **Refresh after new vault tips:** Run `powershell -ExecutionPolicy Bypass -File "D:\Axiom_Vault\03 Resources\init_project_anchor.ps1" -ProjectPath "." -SpecName "EarnWell" -Profile mobile -RefreshDocs`.

### Graph-First Codebase Navigation (Token Saver)
- When `.graphify/graph.json` exists, run `graphify summary --graph .graphify/graph.json` -> `graphify query "<terms>" --budget 1500` (or `path`/`explain`/`minimal-context`) before broad scans, then read only cited `source_file` lines.
- **NEVER read raw `.graphify/graph.json` directly.** Refresh strictly with zero-LLM `graphify update --no-description --no-label .` (auto-refreshed via git post-commit hook; no `graphify watch` daemons).
- Flutter/Dart: Graphify covers `backend/` and `android/`; use targeted grep/line reads for `mobile/lib/*.dart`.

---

## 3. Core Engineering Discipline (5-Phase Playbook)
1. **No "Vibe Coding":** Build one feature / one component / one route per turn.
2. **Specification First:** Check `PROJECT_SPEC.md` before coding; never guess database columns (YAGNI) or couple controllers directly to concrete drivers (DIP).
3. **Empirical Verification:** Never claim done without running real verification (`npm run build`, `npm test`, `flutter test`, or live endpoint checks).
4. **Zero-Downtime Debugging:**
   - **Vercel Cloud:** Never debug on `main`; use a feature/debug branch and verify on Preview URL.
   - **Phone NAS (Termux):** Test on laptop (`D:\Projects\...`), push clean code, run `pm2 reload <service>`.
   - **Local Daemons:** Use `+100` port offset and a separate test database.
5. **Universal AI Gateway (OmniRoute):** If using LLMs/OCR/embeddings, use the OpenAI-compatible SDK against `AI_GATEWAY_URL` (`http://localhost:20128/v1`) with intent aliases (`auto`, `fast`, `smart`, `vision`).
6. **Pre-Launch Audit:** Run `/audit` before merging production releases or deploying.

---

## 4. Path-Scoped Rule Modules (Auto-Loaded by Path)
- `.claude/rules/*.md`, `.cursor/rules/*.mdc`, `.agents/rules/*.md` enforce backend security, frontend dark-mode UX & kinetic polish, mobile/Flutter edge rules, DevOps hardening, and capstone documentation sync only when editing matching directories.

---

## 5. Session-End Sync (Obsidian Memory)
1. Save any reusable bug fix or architectural insight to `D:\Axiom_Vault\03 Resources\Lessons Learned\YYYY-MM-DD -- <Short Title>.md` (`type: lesson` + canonical category).
2. Update `D:\Axiom_Vault\01 Projects\EarnWell.md` (`updated:`, `status:`, checkpoint, checklist) and prepend a short note to `D:\Axiom_Vault\Vault Changelog.md`.
3. Run `powershell -ExecutionPolicy Bypass -File "D:\Axiom_Vault\03 Resources\sync_vault_git.ps1"` to back up vault updates cleanly.
