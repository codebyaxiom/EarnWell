---
type: resource-guide
category: security
applies_to: [web, backend, ai-python]
when_to_read: "When hardening LLM prompts, AI agents, RAG pipelines, or MCP tool integrations against attacks"
title: AI & Agent Red-Teaming Security Toolkit
created: 2026-12-20
updated: 2026-12-20
tags:
  - security
  - ai-agents
  - red-teaming
  - llm
  - mcp
  - appsec
---

# AI & Agent Red-Teaming Security Toolkit

> **Core Principle:** *"Passing QA is not the same as surviving an attack."* Distilled from `kerem.tech`'s open-source AI security stack covering Model, App, and Agent/MCP layers.

---

## 1. Seven Free Open-Source Red-Teaming Tools (By Layer)

| Layer | Tool | Purpose & When to Use | Link |
| :--- | :--- | :--- | :--- |
| **Model** | **garak** | Broad LLM vulnerability scanner running known adversarial probe suites. | https://garak.ai |
| **Model** | **PyRIT** | Multi-turn red-teaming driven by a second attacker model to uncover chained exploits. | https://microsoft.github.io/PyRIT/ |
| **App** | **promptfoo** | Automated red-teaming against your app endpoints with graded pass/fail evaluation of every reply. | https://www.promptfoo.dev/docs/red-team/ |
| **App** | **DeepTeam** | OWASP-mapped LLM security test suites written in Python. | https://www.trydeepteam.com |
| **App** | **Spikee** | Prompt injection test kit including instructions hidden inside ingested documents (RAG/uploads). | https://spikee.ai |
| **Agent** | **Agentic Radar** | Maps agent workflows, tool call graphs, and risky capability combinations. | https://github.com/splx-ai/agentic-radar |
| **Agent / MCP** | **MCP Scanner** | Audits MCP servers and flags poisoned tool descriptions before agents execute them. | https://github.com/cisco-ai-defense/mcp-scanner |

---

## 2. Practical Red-Teaming Guardrails

- **Clean Scans != Unbreakable:** A passing scan only proves known probes failed against the tested prompts/config; keep deterministic backend validation and human approval gates on destructive tool calls.
- **Model Cost Awareness:** Several tools (`PyRIT`, `promptfoo` red-team mode) require an attacker/grader model to generate and score attacks; use sandboxed or low-cost tiers with rate caps.
- **Authorized Scope Only:** Run red-team scanners strictly against systems, staging URLs, and APIs you own or have explicit permission to test.

## Related Standards
- [[03 Resources/The 7 Doors of AppSec - Locking Vibe-Coded Applications|The 7 Doors of AppSec]]
- [[03 Resources/AI Financial Engineering & Red-Teaming Playbook|AI Financial Engineering & Red-Teaming Playbook]]
