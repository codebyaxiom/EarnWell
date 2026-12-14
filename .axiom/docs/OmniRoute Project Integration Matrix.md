---
type: resource-guide
category: ai-agents
applies_to: [web, ai-python, mobile]
when_to_read: "When wiring OpenAI SDK / AI completions / vision OCR / embeddings into backend code"
title: OmniRoute Universal Project Integration Matrix
updated: 2026-09-18
tags:
  - omniroute
  - ai-gateway
  - llm-routing
  - architecture
  - api-optimization
---

# 🌐 OmniRoute Universal Project Integration Matrix

> **Core Objective:** Eliminate upstream API key sprawl, simplify backend codebases, and guarantee zero-cost multi-model fallback across all Axiom projects by routing all LLM requests through the local/edge **OmniRoute Gateway** (`http://localhost:20128/v1`).

---

## 🎯 Why OmniRoute in Every Project?

Before OmniRoute, every project implemented its own isolated AI integration:
* Custom SDK dependencies (`@google/genai`, `groq-sdk`, `@anthropic-ai/sdk`, `openai`) in each `package.json` or `requirements.txt`.
* Fragmented `.env` files with duplicate API keys across 10 folders.
* Inconsistent rate-limit (HTTP 429) retry logic and hardcoded cascading fallbacks.

**With OmniRoute:**
1. **Single SDK Contract:** Every backend (Node.js Express, Python FastAPI, Django) interacts strictly with the universal OpenAI-compatible endpoint: `base_url="http://localhost:20128/v1"`, `api_key="omniroute"`.
2. **Centralized Key Management:** Upstream keys (Gemini, OpenRouter, Groq, NVIDIA NIM, Grok/xAI) are configured **once** in OmniRoute.
3. **Model Aliasing & Virtualization:** Projects do not hardcode model IDs. They request intent aliases (`model="fast"`, `model="smart"`, `model="vision"`, or `model="auto"`). OmniRoute dynamically routes to the highest-priority available free-tier provider.
4. **Resilience:** If Gemini hits a rate limit, OmniRoute instantly fails over to Groq or OpenRouter before the client backend ever sees an error.

---

## 📊 Comprehensive Project Integration Matrix

| Project | Primary AI Tasks | Current AI Implementation | OmniRoute Integration Plan | Optimization Impact |
| :--- | :--- | :--- | :--- | :--- |
| **[[01 Projects/BudgetPH\|BudgetPH v2]]** | Receipt OCR extraction, 6-channel financial advice, budget insights | Hardcoded Gemini Flash + Groq fallback in `backend/routes/aiRoutes.js` | Replace custom try/catch fallback cascade with single `OpenAI` client pointing to OmniRoute (`model="vision"` for receipts, `"fast"` for chat). | Eliminates 180+ lines of custom fallback code; unifies OCR and chat under 1 client. |
| **[[01 Projects/InstraPlan\|InstraPlan]]** | Official QSU accomplishment narrative rewriting, academic schedule parsing | Direct Gemini API calls in Express backend | Route narrative synthesizer to OmniRoute (`model="smart"`). | Zero rate-limit lockouts during batch monthly report generation; zero hardcoded Google keys in `.env`. |
| **[[01 Projects/CodeEval-AI\|CodeEval-AI]]** | Socratic debugging hints, student misconception diagnosis, AST explanations | Socratic tutor module calling raw LLMs | Direct all student code explanation queries to OmniRoute (`model="smart"`). | Frees instructor from paying API fees for hundreds of student test runs; leverages multi-tier free tokens. |
| **[[01 Projects/SmartFaculty\|SmartFaculty]]** | Automated narrative accomplishment synthesis from timetable logs | Custom multi-model adapter (Claude / GPT / Gemini / Groq) | OmniRoute replaces the custom multi-model adapter completely. OmniRoute handles provider switching natively. | Removes redundant multi-SDK abstraction layer; uses single standard client. |
| **[[01 Projects/Axiom Jarvis\|Axiom Companion]]** | Real-time conversational voice brain, cognitive memory synthesis | Python FastAPI calling Gemini Flash 2.0 and Groq Llama 3.3 70B directly | Switch `llm_cascade.py` to `OpenAI(base_url="http://localhost:20128/v1", api_key="omniroute")`. | Instant failover; zero latency spikes when Gemini free tier throttles. |
| **[[01 Projects/EduPredict\|EduPredict]]** | Automated academic counseling recommendations from SHAP feature attributions | Deterministic template strings | Add optional generative counseling summaries via OmniRoute (`model="fast"`). | Adds natural, personalized student intervention advice with 0 external API setup. |
| **[[01 Projects/CLASSMATE-AI\|CLASSMATE-AI]]** | Timetable conflict explanation, teacher workload justification reports | Python raw logic | Add narrative explanation endpoint via OmniRoute (`model="smart"`). | Converts raw genetic algorithm constraint logs into human-readable faculty briefs. |
| **[[01 Projects/ScholarShield\|ScholarShield (Future)]]** | Perplexity & burstiness scoring, paraphrase semantic analysis | Planned FastAPI NLP engine | Point paraphrase detection explanations to OmniRoute (`model="smart"`). | 100% private, on-premise AI evaluation without external vendor lock-in. |

---

## 💻 Standard Integration Snippets

### 1. Node.js / Express (TypeScript & JavaScript)
```javascript
import OpenAI from "openai";

const ai = new OpenAI({
  baseURL: process.env.AI_GATEWAY_URL || "http://localhost:20128/v1",
  apiKey: process.env.AI_GATEWAY_KEY || "omniroute",
});

export async function generateCompletion(prompt, systemPrompt = "") {
  const response = await ai.chat.completions.create({
    model: "auto", // OmniRoute auto-routes to best available free model
    messages: [
      { role: "system", content: systemPrompt },
      { role: "user", content: prompt },
    ],
    temperature: 0.7,
  });
  return response.choices[0].message.content;
}
```

### 2. Python (FastAPI / Django / Scripts)
```python
import os
from openai import OpenAI

client = OpenAI(
    base_url=os.getenv("AI_GATEWAY_URL", "http://localhost:20128/v1"),
    api_key=os.getenv("AI_GATEWAY_KEY", "omniroute")
)

def generate_ai_response(prompt: str, system: str = "") -> str:
    response = client.chat.completions.create(
        model="auto",
        messages=[
            {"role": "system", "content": system},
            {"role": "user", "content": prompt}
        ],
        temperature=0.7
    )
    return response.choices[0].message.content
```

---

## 🌐 Cloud vs. Local Deployment Standard (Tier 1 vs Tier 2 Bridge)

When deploying to **Vercel Serverless (Tier 1)**:
* By default, Vercel edge functions cannot reach `http://localhost:20128`.
* **The Bridge Strategy:**
  1. **Option A (Local & Staging):** `AI_GATEWAY_URL=http://localhost:20128/v1` (100% OmniRoute during local development and testing).
  2. **Option B (Homelab Tunnel):** Expose OmniRoute through a secure Cloudflare Tunnel (e.g. `https://gateway.yourdomain.com/v1`) with an inbound bearer token.
  3. **Option C (Cloud Production Direct Fallback):** If the gateway tunnel is offline, the backend falls back to the direct Gemini API key provided in Vercel environment variables.
