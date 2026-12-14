---
type: resource-guide
category: devops-infra
applies_to: [all]
when_to_read: "When setting up branches, commits, pull/push workflows, or release tags"
updated: 2026-12-13
---

# 🐙 Git & GitHub Deployment Guide

**Git Version installed on laptop:** `git version 2.55.0`

---

## 🔍 Git vs. GitHub: What is the difference?

| Tool | What It Is | Purpose |
| :--- | :--- | :--- |
| **Git (Local)** | Version control software on your laptop. | Acts as a **Time Machine**. Saves checkpoints (`commits`) of your code so you can undo mistakes anytime. |
| **GitHub (Cloud)** | Online platform (owned by Microsoft) that hosts Git repositories. | Acts as **Cloud Backup**, **Portfolio Showcase**, and **Web Deployment Trigger**. |

---

## 🌟 Top 4 Pros of Using Git & GitHub

1. **Time Machine (Never Lose Code):**
   * If a new feature breaks your app, you can roll back to a working version in 2 seconds with `git checkout` or `git revert`. No more `final_v2_final_FINAL.zip` folders!
2. **Cloud Backup (Laptop Safety):**
   * If your laptop crashes, lost data is zero problem. All your code is safe in your private or public GitHub repositories.
3. **Automatic Free Web Deployment (Live on the Internet):**
   * **Yes!** Connecting GitHub to free modern hosts (**Vercel**, **Netlify**, or **GitHub Pages**) deploys your web app live to the internet with a real URL (e.g. `https://my-app.vercel.app`) automatically whenever you push code!
4. **Developer Portfolio:**
   * Your GitHub profile shows green activity squares that prove your skills to employers and clients.

---

## ⚡ The Standard 3-Command Workflow

Whenever we complete a feature task in our roadmap:

```bash
# 1. Stage modified files
git add .

# 2. Save a checkpoint with a clear message
git commit -m "feat: Add user login form and navbar"

# 3. Push code live to GitHub & deploy to the web
git push origin main
```

---

## 🌐 How GitHub Deploys Your App to the Web

```mermaid
flowchart LR
    LocalCode["1. Code on Laptop"] -->|git push| GitHub["2. GitHub Repository"]
    GitHub -->|Automatic Trigger| Vercel["3. Vercel / Netlify / GitHub Pages"]
    Vercel --> LiveWeb["4. Live Website URL\n(https://your-app.vercel.app)"]
```
