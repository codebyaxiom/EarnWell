---
type: resource-guide
category: ai-agents
applies_to: [web, ai-python, mobile, homelab]
when_to_read: "When configuring or debugging local OmniRoute LLM gateway aliases on port 20128"
title: OmniRoute Architecture & Developer Field Guide
created: 2026-09-07
updated: 2026-09-07
tags:
  - ai
  - dev-tools
  - omniroute
  - proxy
  - llm-routing
  - cheat-sheet
---

# 🚀 OmniRoute Architecture & Developer Field Guide

> [!abstract] Overview
> **OmniRoute** is a local, quota-aware AI gateway and proxy. It acts as an intelligent intermediary between your development environments (**VS Code**, **Cursor**, **Trae**, **CLI agents**) and upstream LLM providers (**Gemini**, **NVIDIA NIM**, **Grok/xAI**, **OpenRouter**, etc.).
> 
> * **Local Gateway URL:** `http://localhost:20128/v1`
> * **Dashboard:** `http://localhost:20128/dashboard`
> * **Desktop Launcher:** `Desktop/Start OmniRoute.bat`

---

## 📑 Quick Navigation
1. [[#1. Core Routing & Gateways]]
2. [[#2. Context & Token Compression Engines]]
3. [[#3. Tools & Agent Fleet]]
4. [[#4. Integrations & Network]]
5. [[#5. Visual UI Debugging (Screenshots to Code via Vision)]]
6. [[#6. Step-by-Step Walkthrough of the 3 Core Recipes]]
7. [[#7. Free API Capacity Audit (Are 4 APIs Enough?)]]

---

## 1. Core Routing & Gateways

```mermaid
flowchart LR
    IDE[VS Code / Cursor / Trae] -->|One Endpoint| GW[OmniRoute Gateway]
    GW --> C[Combos / Routing Engine]
    C -->|Priority 1| P1[Google Gemini 2.5 Pro]
    C -->|On Rate Limit| P2[NVIDIA Nemotron Ultra]
    C -->|On Rate Limit| P3[xAI Grok-3 mini]
    C -->|On Rate Limit| P4[OpenRouter Free Stack]
```

### 🌐 Endpoints
* **What it is:** The local URLs exposed by OmniRoute mimicking standard API formats (OpenAI `/v1/chat/completions`, Anthropic `/v1/messages`, Gemini format).
* **Development Use:** Copy-paste this URL into any custom Python script, FastAPI/Next.js backend, LangChain/LlamaIndex app, or new IDE.
* **Config Snippet:**
  ```python
  from openai import OpenAI
  client = OpenAI(base_url="http://localhost:20128/v1", api_key="omniroute")
  response = client.chat.completions.create(model="auto", messages=[...])
  ```

### 🔑 API Keys
* **What it is:** Inbound access tokens protecting OmniRoute itself.
* **Development Use:** Leave open on `localhost`. Use this if you deploy OmniRoute to a home server or VPS so LAN clients authenticate securely.

### 🗄️ Providers
* **What it is:** Upstream hub connecting your actual AI accounts (Gemini, NVIDIA, xAI, OpenRouter).
* **Development Use:** Add/remove keys, test connection health, and toggle specific models.

### 📦 Embedded Services
* **What it is:** Local in-process utilities (SQLite/Chroma vector store, semantic cache, local embeddings).
* **Development Use:**
  * **Semantic Caching:** If your coding agent repeatedly asks repetitive questions (e.g. repeated file inspections), OmniRoute returns the cached response in **0ms with 0 tokens spent**.

### 🔀 Combos *(Essential)*
* **What it is:** Virtual meta-models that bundle multiple real models into a single identifier.
* **Development Use:** Select `auto` or custom combo `free-coder` in your IDE. OmniRoute automatically waterfalls down your list if rate limits occur.

### 🛠️ Combo Studio
* **What it is:** Visual node-graph editor for routing logic.
* **Development Use:** Visually construct conditional rules: *"If prompt > 64k tokens, route to Gemini 2.5; otherwise route to Grok-3; if error 429, fallback to NVIDIA."*

### 🎛️ Provider Quota
* **What it is:** Live telemetry tracking remaining RPM, TPM, and daily reset timers across all free tiers.
* **Development Use:** Check which free accounts are running low before starting a massive multi-file refactor.

### 🍰 Quota Sharing
* **What it is:** Fair-share resource scheduler.
* **Development Use:** Prevents a heavy background coding agent from burning all free tokens while you code in Cursor or Trae.

---

## 2. Context & Token Compression Engines

> [!tip] Why This Matters
> Free tiers have strict rate and token caps. OmniRoute includes a **12-engine compression stack** that cuts boilerplate code diffs, logs, and prompt fluff by **15% to 90%** before sending them upstream.

| Engine | Mechanism | When to Use in Dev |
| :--- | :--- | :--- |
| **Caveman** | Strips conversational filler, polite framing, and boilerplate from prompts while preserving core instructions. | Turn ON by default for autonomous coding agents. |
| **RTK (Reduction Tool Kit)** | Specifically filters repetitive code diffs, file trees (`ls -R`), git status clutter, and duplicate terminal outputs. | **Highest value for coding.** Cuts massive git diffs by up to 80%. |
| **Headroom** | Compacts tabular data, SQL dumps, and CSV outputs into ultra-dense serialized formats. | When feeding large database query outputs or datasets to an LLM. |
| **Session Dedup** | In multi-turn chat, agents repeatedly resend the whole history. Dedup replaces redundant blocks across turns with back-references. | Long coding sessions spanning 20+ turns in Cursor/Trae. |
| **CCR (Context Markers)** | Replaces static project documentation with dynamic retrieval markers. | When working in large codebases with heavy docs. |
| **LLMLingua** | Uses an ultra-light local model to prune low-information words based on perplexity. | Heavy text analysis and documentation reviews. |
| **Lite / Aggressive / Ultra** | Preset dials: **Lite** (formatting/whitespace), **Aggressive** (context aging), **Ultra** (maximum pruning). | Use **Lite** for precision coding; switch to **Aggressive** when running out of context. |
| **OmniGlyph** | Encodes dense context into compact visual representations for multimodal vision models. | Experimental multimodal workloads. |
| **Compression Studio** | Interactive sandbox to test compression on a snippet and verify code fidelity. | Testing if a compression setting alters sensitive code syntax. |
| **Exclusions** | Whitelist rules (by model or regex) that bypass compression entirely. | When generating strict regexes, cryptographic code, or license text where exact syntax is paramount. |

---

## 3. Tools & Agent Fleet

### 💻 CLI Code & CLI Agents
* **What it is:** One-click launch and configuration for terminal agents (**Claude Code**, **Aider**, **OpenCode**, **Codex**).
* **Development Use:** Launch terminal-based agents that inherit your exact OmniRoute free-tier cascade with zero manual config.

### 🤝 ACP Agents (Agent Communication Protocol)
* **What it is:** Open protocol allowing heterogeneous agents to coordinate.
* **Development Use:** Allows a planner agent (e.g. Claude) to delegate execution tasks to an implementation agent (e.g. Codestral or DeepSeek) via standardized message passing.

### 🎭 Conductor (Agent Fleet)
* **What it is:** Orchestrator to supervise multiple concurrent coding agents.
* **Development Use:** Run a "fleet": Agent A writes frontend components, Agent B writes backend routes, and Agent C writes Cypress/Playwright tests simultaneously.

### 🌉 Agent Bridge
* **What it is:** Transparent traffic interceptor for IDE-internal agents (Cursor Agent, Trae Builder, Copilot Chat).
* **Development Use:** Intercepts what the IDE agent is sending secretly under the hood to log, compress, or reroute it.

### 🔍 Traffic Inspector *(The Super Debugger)*
* **What it is:** Real-time network inspector (like Chrome DevTools or Wireshark) for LLM payloads.
* **Development Use:**
  * See the exact raw prompt your IDE sent (including hidden system prompts).
  * Debug why an AI hallucinated or failed a tool call by reading the raw JSON payload.
  * Inspect exact token usage and latency per request.

### 🌐 Discovery
* **What it is:** Built-in scanner auditing the web for newly released free LLM tiers, keyless endpoints, and trial credits, keeping your free pool updated.

---

## 4. Integrations & Network

### 🔌 API Endpoints
* **What it is:** Expose custom URLs with dedicated rate-limits, model overrides, or auth tokens.
* **Development Use:** Create a separate endpoint `http://localhost:20128/v1/fast-test` that only routes to high-speed models for running quick unit tests.

### 🪝 Webhooks
* **What it is:** Event-driven notifications triggered by OmniRoute.
* **Development Use:** Send a notification to Discord, Telegram, or Windows tray when a free provider hits 90% quota.

### 🛡️ Proxy
* **What it is:** Outbound network proxy settings (HTTP/HTTPS/SOCKS5) and TLS stealth.
* **Development Use:** Route requests through a proxy if a specific AI provider has geographic restrictions in your region.

---

## 5. Visual UI Debugging (Screenshots to Code via Vision)

> [!important] Can you send screenshots to Claude Code through OmniRoute?
> **YES, 100% supported!** OmniRoute contains a built-in **Modality Bridge** that converts image payloads on the fly.

```mermaid
flowchart TD
    Screenshot[Pasted Screenshot / Image File] --> ClaudeCode[Claude Code / Cursor / Trae]
    ClaudeCode -->|Anthropic Image Payload| Bridge[OmniRoute Modality Bridge]
    Bridge -->|Auto-Converts Format| TargetModel[Multimodal Vision Model]
    TargetModel -->|Option 1| M1[Google Gemini 2.5 Pro - Native Vision]
    TargetModel -->|Option 2| M2[xAI Grok-3 Vision - Native Vision]
    TargetModel -->|Option 3| M3[OpenRouter Multimodal Models]
```

### How to use it in practice:
1. **Take a screenshot** of your warped UI (e.g. `Win + Shift + S`).
2. **In Claude Code or your IDE chat**:
   * **Drag & drop** the image directly into the chat window, OR
   * **Paste** from clipboard (`Ctrl + V`), OR
   * **Reference the path**: `"Look at @./screenshot.png. The navigation bar items are wrapping incorrectly on mobile screens. Inspect styles/navbar.css and fix the flexbox layout."`
3. **What happens behind the scenes:**
   * Claude Code formats the image as an Anthropic image block.
   * OmniRoute's **Modality Bridge** detects that the active model in your combo (e.g. Gemini 2.5 Pro) uses Google's `inlineData` format, translates it automatically, and delivers the visual pixels to the model.
   * The model inspects the layout distortion and generates the precise CSS/HTML fix.

---

## 6. Step-by-Step Walkthrough of the 3 Core Recipes

### 🍳 Recipe 1: The "Never-Stop-Coding" Free Waterfall
* **The Goal:** You should never see an error message like `429: Too Many Requests` or `Quota Exceeded` in your IDE.
* **Step-by-step Setup:**
  1. Open the OmniRoute dashboard: `http://localhost:20128/dashboard/combos`.
  2. Click on the pre-configured **`auto`** combo (or click **Add Combo** and name it `free-coder`).
  3. Set the strategy to **Priority (Waterfall)**.
  4. Arrange your models in this exact order:
     * **Tier 1:** `gemini/gemini-2.5-pro` (Smartest model, 1M context, best architectural reasoning)
     * **Tier 2:** `nvidia/nemotron-3-ultra-550b-a55b` (Huge open model, exceptional code syntax)
     * **Tier 3:** `xai/grok-3-mini` (Extremely fast, great at quick debugging)
     * **Tier 4:** `openrouter/poolside/laguna-s-2.1:free` & `openrouter/free` (Emergency safety net)
  5. Click **Save Combo**.
  6. In **VS Code / Cursor / Trae**, set your active model to **`auto`**.

---

### 🍳 Recipe 2: Slashing Token Bloat on Git Diffs by 80%
* **The Goal:** A single `git diff` on a refactored project can be 30,000 to 60,000 tokens long. Without compression, a single prompt can consume your entire free hourly quota.
* **Step-by-step Setup:**
  1. Go to `http://localhost:20128/dashboard` → sidebar section **COMPRESSION CONTEXT**.
  2. Click **RTK (Reduction Tool Kit)**:
     * Toggle **Enable RTK** to `ON`.
     * Check **Diff Compaction** (removes unchanged surrounding code lines).
     * Check **Command Output Filter** (strips progress bars, terminal ANSI escape codes, and noisy build logs).
  3. Click **Caveman**:
     * Toggle **Enable Caveman** to `ON`.
     * Set Mode to **Moderate** (strips polite filler words and boilerplate from prompts without affecting code integrity).
  4. Click **Session Dedup**:
     * Toggle to `ON`. When an IDE agent sends turn #15 of a conversation, OmniRoute dedupes the repeated file contents sent in turns #1 through #14.
* **Result:** Your average token usage per coding turn drops by **60% to 85%**.

---

### 🍳 Recipe 3: Debugging Agent Failures with Traffic Inspector
* **The Goal:** Your agent edited the wrong function or gave up saying "I cannot complete this task". You need to know *why*.
* **Step-by-step Setup:**
  1. Keep the dashboard open at `http://localhost:20128/dashboard/traffic` (Traffic Inspector).
  2. In Cursor, Trae, or Claude Code, execute your prompt.
  3. In the Traffic Inspector table, a new line will appear showing:
     * **Latency (ms)**
     * **Input / Output Token Count**
     * **Status Code (200 OK, 429 Rate Limit, etc.)**
     * **Model routed to**
  4. Click on that request row:
     * **Request Tab:** View the raw system instructions that Cursor/Trae secretly injected into your prompt.
     * **Tool Calls Tab:** See the exact file paths the model attempted to open.
     * **Fallback History:** If provider #1 returned an error, you will see the exact moment OmniRoute caught the failure and shifted the payload to provider #2 without your IDE crashing.

---

## 7. Free API Capacity Audit (Are 4 APIs Enough?)

### Current Stack Audit:
| Provider | Free Allowance | Speed | Quality | Role in your Stack |
| :--- | :--- | :--- | :--- | :--- |
| **Google Gemini** | ~15 RPM, ~1M tokens/day | Very Fast | ⭐⭐⭐⭐⭐ (Pro) | **Primary Brain:** Architecture, complex logic, large file refactors. |
| **NVIDIA NIM** | ~40 RPM, free credits + ongoing dev access | Fast | ⭐⭐⭐⭐ (Nemotron) | **Code Synthesizer:** Deep learning & algorithm syntax. |
| **xAI (Grok)** | Trial / Promo quota (~$25 or rate-limited free) | Blazing | ⭐⭐⭐⭐ (Grok-3) | **Fast Debugger:** Small bug fixes, unit tests, quick explanations. |
| **OpenRouter** | Unlimited on `:free` models | Medium | ⭐⭐⭐ (Laguna/North) | **Safety Net:** Guarantees you never receive an outage error. |

### The Verdict:
> **For 90% of developers, this 4-provider stack is MORE than enough.**  
> When combined with **RTK + Caveman token compression**, your effective daily token capacity is multiplied by ~3x to 5x.

### 🛡️ The 2 Additions to Make It 100% Unbreakable:
If you want absolute certainty that you will **never** wait for a quota reset, add these two free keys into OmniRoute (both take 60 seconds, no credit card):

1. **Groq (`console.groq.com`)**
   * **Why:** The fastest LLM inference on earth (~300–500 tokens/second).
   * **Free quota:** ~30 RPM, generous daily per-model caps.
   * **Best model:** `llama-3.3-70b-versatile` or `deepseek-r1-distill-llama-70b`.
2. **Mistral AI (`console.mistral.ai`)**
   * **Why:** Offers **Codestral** (one of the highest-rated open coding models, specifically tuned for syntax, fill-in-the-middle, and tests).
   * **Free quota:** Free dev API key with monthly free token allocation.
