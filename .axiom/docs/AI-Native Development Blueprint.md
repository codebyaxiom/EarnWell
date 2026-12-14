---
type: resource-guide
category: engineering
applies_to: [all]
when_to_read: "When starting a new project, defining specs, or structuring 5-phase implementation"
updated: 2026-12-13
---

# 📘 The AI-Native Development Playbook: Building Systems with AI Agents

This blueprint outlines the industry-standard procedure for turning ideas in your mind into robust, production-ready software systems using AI pair-programming agents.

---

## 🛑 The Core Problem: "Vibe Coding" vs. "Structured Engineering"

* **Vibe Coding (Wrong Way):** Asking the AI "Build me a complete social media app" in one prompt.
  * *Result:* Context decay, hallucinated dependencies, broken code, and messy architecture.
* **Specification-Driven Engineering (Correct Way):** Acting as the **Architect & System Designer** while the AI acts as your **Senior Software Engineer & Implementer**.
  * *Result:* Clean architecture, testable code, fast execution, and zero confusion.

---

## 🎯 The 5-Phase AI Development Framework

```mermaid
flowchart TD
    Phase1["1. INTENT & SPEC\n(Define WHAT & WHY)"] --> Phase2["2. ARCHITECTURE & TASKS\n(Break into Bite-Sized Modules)"]
    Phase2 --> Phase3["3. MODULAR EXECUTION\n(Build 1 Feature at a Time)"]
    Phase3 --> Phase4["4. EMPIRICAL VERIFICATION\n(Build, Test & Run)"]
    Phase4 --> Phase5["5. KNOWLEDGE CAPTURE\n(Document in Obsidian)"]
```

---

### Phase 1: Idea to Specification (The `SPEC.md`)
* **💡 Recommended Model:** `Claude Opus 4.6 (Thinking)` or `Gemini 3.1 Pro (High)`
Before writing a single line of code, define the **Intent** inside an Obsidian Project Note:

1. **Problem Statement:** What exact problem does this system solve?
2. **Target Users & Core User Journeys:** What are the 3-5 main actions a user takes?
3. **Non-Negotiable Constraints:**
   * Tech Stack (e.g., React + Vite, Vanilla CSS, Node.js, SQLite/Supabase).
   * Design System (Color palette, dark mode, mobile responsiveness).
4. **Data Entities & Schema:** What objects exist? (e.g., `User`, `Task`, `Project`).

---

### Phase 2: Technical Architecture & Task Decomposition
* **💡 Recommended Model:** `Claude Sonnet 4.6 (Thinking)` or `Gemini 3.1 Pro (Low)`
Divide the big idea into small, independent building blocks. **Never ask AI to build everything at once.**

1. **Folder Architecture:** Agree on file structure before generating files.
2. **Modular Roadmap (The Task List):**
   * Task 1: Setup project foundation & CSS design system tokens.
   * Task 2: Build Data Models & State Management.
   * Task 3: Build Navigation & Shell Layout.
   * Task 4: Implement Core Feature A (e.g. Auth / Task List).
   * Task 5: Implement Core Feature B (e.g. Analytics / Charts).
   * Task 6: Connect API / Persistence Layer.

---

### Phase 3: Scoped Execution (One Feature Per Turn)
* **💡 Recommended Model:** `Gemini 3.6 Flash (High)` or `Claude Sonnet 4.6 (Thinking)`
Execute the roadmap **one task at a time**:

* **Input:** Give the AI the specific task, exact requirements, and relevant source files.
* **Implementation:** The AI writes clean code for *only* that component.
* **Context Preservation:** Keeping tasks focused prevents the AI from forgetting earlier architectural rules.

---

### Phase 4: Empirical Verification (No Guesswork)
* **💡 Recommended Model:** `Gemini 3.6 Flash (Medium)` (or `Claude Sonnet` for hard bug fixes)
Never assume code works just because it compiled or generated:

* **Automated & Manual Checks:** Run `npm run dev`, test UI components, verify API endpoints.
* **Diagnostic Rule:** If an error occurs, inspect raw log tracebacks immediately rather than guessing fixes.

---

### Phase 5: Knowledge Capture & Git Sync
* **Recommended Model:** `Gemini 3.6 Flash (Low / Medium)`
Once a feature or system phase is complete, perform **all three** knowledge capture steps:

#### 5A. Update the Project Hub
* Update your Obsidian project hub (`01 Projects/<Project Name>.md`) with completed tasks, current status, and next steps.
* Push code live to GitHub repository (`git push origin main`).

#### 5B. Capture Lessons Learned (Mandatory)
* For each significant discovery, bug fix, or architectural decision made during this session, create a new lesson file:
  * **Location:** `03 Resources/Lessons Learned/`
  * **Template:** Use `[[Lesson Learned Template]]` with proper YAML frontmatter
  * **Filename:** `YYYY-MM-DD -- <Short Descriptive Title>.md`
* Categories: `debugging`, `architecture`, `frontend`, `backend`, `devops`, `ai-workflow`, `tooling`
* Each lesson must include: Context, Problem/Discovery, Solution/Pattern, and a one-liner Key Takeaway.

#### 5C. Cross-Project Knowledge Sharing
* Before starting any new session, scan `03 Resources/Lessons Learned/_Lessons Index.md` for relevant prior knowledge.
* Apply documented patterns and avoid documented pitfalls from past projects.
* This is how institutional memory compounds across all projects over time.

---

## 🔄 How to Add New Features Later (Living Specifications)

In software engineering, project specifications are **living documents**. When you decide to add a new feature to an existing or in-progress system, follow this **4-Step Feature Evolution Protocol**:

```mermaid
flowchart LR
    A["1. Update Project Spec\n(Add New Feature section)"] --> B["2. Impact Check\n(Check Schema & Components)"]
    B --> C["3. Append Scoped Tasks\n(Add Task 7, 8 to Roadmap)"]
    C --> D["4. Build & Verify\n(Ensure no breaking changes)"]
```

1. **Step 1: Update the Spec First (Never code immediately):**
   * Go to your project note in Obsidian (`D:\Axiom_Vault\01 Projects\<Project Name>.md`).
   * Add a section: `## 🚀 Feature Addition: [New Feature Name]`.
   * Write 2–3 bullet points describing what the new feature should do.
2. **Step 2: Perform an Impact Analysis:**
   * Before writing code, ask the AI: *"Does adding [New Feature] break or change our existing database schema, components, or API routes?"*
   * This guarantees that new features won't break existing working code.
3. **Step 3: Append New Scoped Tasks to Roadmap:**
   * Add new tasks to the end of the project roadmap (e.g. `Task 7: Build Push Notification Service`).
4. **Step 4: Execute & Verify:**
   * Build the new feature task-by-task and verify that the existing features still work cleanly alongside the new addition.

---

## 🤖 Automatic Session Checkpoints & Memory Handover

To eliminate manual typing and context degradation, the AI automatically performs progress checkpoints and memory handovers:

```mermaid
flowchart TD
    Trigger{"Trigger Detected:\n- Phase/Milestone Completed OR\n- Long Chat Context Threshold"} --> AutoSave["1. Auto-Save Progress to Obsidian\n(Update 01 Projects/<Project>.md)"]
    AutoSave --> Notify["2. Notify User with Fresh Chat Prompt"]
    Notify --> NewChat["3. User Starts Fresh Chat & Pastes Prompt"]
    NewChat --> Resume["4. AI Reads Obsidian Note & Resumes Instantly"]
```

### Automatic Checkpoint Triggers:
1. **Milestone / Phase Completion:** When a roadmap phase (e.g. Phase 1 Setup) finishes.
2. **Chat Length Threshold:** When the conversation transcript becomes long.

### What the AI Does Automatically:
* **Auto-Saves State:** Writes current completed tasks, next task, and file list directly to `D:\Axiom_Vault\01 Projects\<Project Name>.md`.
* **Notifies You:** Provides a simple copy-paste prompt to start your fresh chat session effortlessly.

---

## 💡 Summary Rule of Thumb

> **You are the Pilot (Architect). The AI is the Co-Pilot (Engine).**
> * You decide **where the plane goes** (Requirements, Data Models, UI Layout, User Flows).
> * The AI **flies the plane** (Writing clean functions, styling, debugging, generating tests).


