---
paths:
  - ".github/**"
  - "Dockerfile*"
  - "docker-compose*"
  - "vercel.json"
  - "nginx*"
  - "scripts/**"
---

# DevOps, CI/CD & Production Deployment Standards

> This rule activates automatically ONLY when an AI agent reads or modifies CI workflows, containers, proxy configs, or deployment scripts.

---

## 1. CI/CD & Serverless Production Invariants
* **CI Pipeline Gate:** Every production repo should maintain `.github/workflows/ci.yml` running clean installs, automated unit/integration tests, and `npm run build` / `flutter test` on pull requests and `main`.
* **Vercel Express Serverless Routing:** Do NOT use the Express framework preset blindly on monorepo subpaths without verifying root dependency sync and explicit API rewrites in `vercel.json` (prevents HTTP 500 `FUNCTION_INVOCATION_FAILED`).
* **Build Sourcemap Quarantine:** Disable source maps (`build: { sourcemap: false }`) in production Vite/bundler configs so source code stays private.

---

## 2. Zero-Downtime Debugging & Staging Isolation
* **Cloud Apps (Vercel):** Never debug on `main`. Open a branch (`debug/...` or `hotfix/...`) and verify on the Vercel Preview URL before merging.
* **Phone NAS (Termux / PM2):** Never edit live scripts on the phone via SSH. Shadow-stage and test on laptop (`D:\Projects\...`), sync verified files, and reload atomically with `pm2 reload <service>`.
* **Local Daemons:** Test with a `+100` port offset (`8100`) and isolated `test.db` so `axiom_watchdog.py` is never disrupted.

---

## 3. VPS, Docker & Firewall Hardening
*Reference: `D:\Axiom_Vault\03 Resources\VPS Exposure & Docker-UFW Server Hardening Guide.md`*
* **UFW Default-Deny:** Keep `ufw default deny incoming` with only explicit public ports (`22`, `80`, `443`) open so probes drop silently instead of answering TCP `RST`.
* **Docker Port-Binding Quarantine:** Bind internal containers to localhost (`127.0.0.1:PORT:PORT`) behind Caddy/Nginx because Docker `iptables` chains bypass UFW.
* **Web-Root `.env` Hygiene:** Store `.env` files strictly outside web-served directories (`public/`, `dist/`, `static/`, `www/`).
