---
type: resource-guide
category: engineering
applies_to: [all]
when_to_read: "When selecting frameworks, local databases, or tuning builds for 8GB RAM laptops"
updated: 2026-12-13
---

# 💻 Hardware & Tech Stack Strategy for 8GB RAM / i3 Laptop

**Laptop Specs:** ASUS VivoBook | Intel Core i3-8145U (2.10 GHz) | 8 GB RAM | Intel UHD 620  
**Storage:** 932 GB (830 GB Free)  
**Primary Goal:** Transition from Vanilla HTML/CSS/JS + PHP to Modern Web Stacks without slowing down your system.

---

## ⚡ 8GB RAM Hardware Rules (Performance Guardrails)

To keep your laptop fast and smooth during development:

* ✅ **Embrace Fast, Lightweight Build Tools:** Use **Vite** (instantly starts in 200ms, consumes < 100MB RAM).
* ✅ **Keep Laragon:** Laragon is much faster and lighter on RAM than XAMPP or Docker Desktop.
* ✅ **Leverage Free Cloud Databases:** Offload databases to free cloud tiers (**Supabase / Firebase**) or use local **SQLite** to keep your local RAM free.
* ❌ **Avoid Memory Hogs:** Avoid running Docker Desktop or multiple heavy background servers simultaneously.

---

## 💾 Drive Partitioning & Project Storage Architecture
* **Drive C (`C:\` - ~218 GB):** **OS & Software Installation Only.** Keep this drive lean. Never store project codebases, repositories, or heavy scratch files on C to prevent disk throttling.
* **Drive D (`D:\` - ~712 GB, 700+ GB Free):** **Primary Workspace.** All software projects live in `D:\Projects\` (e.g. `D:\Projects\web_projects`), backups in `D:\back_up\`, and the Second Brain in `D:\Axiom_Vault\`.

---

## 🚀 Recommended Modern Web Stacks (By System Type)

### 1. Modern Interactive Web Apps & SaaS Dashboards (Recommended Upgrade)
* **Frontend:** **Vite + React (or Vue 3 / Alpine.js)** + **Vanilla CSS / Tailwind**
* **Backend & Auth:** **Supabase** (Free cloud PostgreSQL + Instant Auth & API) or **Firebase**
* **Deployment:** **Vercel** / **Netlify** (Free 1-click hosting)
* 💡 *Why:* Lightning fast, zero local RAM pressure, highly requested industry skill.

### 2. Full-Stack Business Apps & E-Commerce (Upgrading your PHP Skills)
* **Stack:** **Laravel + Tailwind CSS + Blade / Livewire** (Running on your local **Laragon**)
* **Database:** MySQL via Laragon / phpMyAdmin
* 💡 *Why:* Builds directly on your existing PHP/Laragon experience while upgrading you to modern, enterprise-grade MVC architecture.

### 3. High-Performance Portfolios & Static Sites
* **Stack:** **HTML5 + Vanilla CSS / Tailwind + Modern JavaScript (ES6+) + Vite**
* **Deployment:** Netlify / GitHub Pages (Free)
* 💡 *Why:* Zero backend required, instant loading, top SEO scores.

---

## 🛠️ Your Modernization Roadmap

```mermaid
flowchart LR
    Current["CURRENT STACK\nVanilla HTML/CSS/JS\nRaw PHP + phpMyAdmin"] --> Step1["STEP 1: Learn Vite + Modern JS\n(Fast build tool)"]
    Step1 --> Step2["STEP 2: Upgrade PHP to Laravel\nOR Learn React + Supabase"]
    Step2 --> Step3["STEP 3: Modern Deployment\n(Vercel / Netlify)"]
```
