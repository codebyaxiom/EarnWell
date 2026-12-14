---
type: resource-guide
category: devops-infra
applies_to: [web, backend, devops, homelab]
when_to_read: "When configuring VPS firewalls, UFW rules, Docker port bindings, or web-root .env hygiene"
title: VPS Exposure & Docker-UFW Server Hardening Guide
created: 2026-12-06
updated: 2026-12-06
tags:
  - security
  - vps
  - docker
  - ufw
  - firewall
  - hardening
  - devops
---

# VPS Exposure & Docker-UFW Server Hardening Guide

> **Core Reality:** Even an unannounced server with no domain, no backlinks, and no marketing is scanned continuously from the moment its public IP goes live. Based on Speedy Devv's empirical EC2 exposure test and RFC 9293 TCP behavior.

---

## 1. Empirical Public-Internet Threat Timeline

1. **Automated IPv4 Sweeps (~74 seconds to first attack):**
   - Scanners like **ZMap** can sweep all ~4.2 billion IPv4 addresses for open port `22` in under an hour.
   - An unannounced Ubuntu server (`OpenSSH :22`, `nginx :80/:443`) received its first attack in **74 seconds** and **9,253+ automated SSH brute-force attempts in a single day** (probing `root`, `admin`, `ubuntu`, `postgres`, `pi`, `oracle`, `git`, `solana`, etc.).
2. **Closed Ports Still Reveal Host Liveness (RFC 9293):**
   - Under **RFC 9293 Section 3.10.7.1**, an unfiltered closed port (such as `2375` Docker API, `3306` MySQL, `6379` Redis, `8080`) replies to a `SYN` packet with a TCP `RST`.
   - `nmap` uses that `RST` response to confirm `Host is up` even when services are stopped.
3. **Certificate Transparency Discovery (~12 seconds):**
   - Within ~12 seconds of issuing a TLS certificate (e.g., Let's Encrypt), the domain is published to public **Certificate Transparency (CT) logs** (`crt.sh`).
   - Automated bots monitor CT feeds in real time and immediately probe new hostnames for exposed Docker APIs (`:2375`) and leaked `/.env` files.

---

## 2. Mandatory VPS & Host Hardening Baseline

- [ ] **UFW Default-Deny Incoming:**
  ```bash
  sudo ufw default deny incoming
  sudo ufw default allow outgoing
  sudo ufw allow OpenSSH
  sudo ufw allow 'Nginx Full'
  sudo ufw enable
  ```
  Closed ports drop packets silently (`filtered` in `nmap`) instead of replying with `RST`.
- [ ] **SSH Key-Only Authentication:** Set `PasswordAuthentication no` and `PermitRootLogin prohibit-password` in `/etc/ssh/sshd_config` (use Ed25519 keys; never allow password auth on public SSH).
- [ ] **Quarantine `.env` Outside Web Roots:** Never store `.env` files inside `public/`, `static/`, `dist/`, `build/`, or `www/` directories served by Nginx, Express static middleware, or Vite. Configure Nginx to explicitly deny dotfiles (`location ~ /\. { deny all; }`).
- [ ] **Zero Public Database or Admin Ports:** Never expose PostgreSQL (`5432`), MySQL (`3306`), Redis (`6379`), or Docker API (`2375`) to `0.0.0.0`.

---

## 3. Critical Docker + UFW Firewall Bypass Pitfall

```mermaid
flowchart LR
    Internet["Public Internet Scanner"] -->|"Port 8080"| DockerIptables["Docker iptables DNAT\n(PREROUTING / DOCKER chain)"]
    DockerIptables -->|"BYPASSES UFW DENY"| Container["Internal Container (:80)"]
    Internet -->|"Safe Pattern"| UFW["UFW / Reverse Proxy (:443)"]
    UFW -->|"Localhost Only\n127.0.0.1:8080:80"| Container
```

- **The Trap:** Publishing container ports with standard Docker syntax (e.g., `-p 8080:80` or `ports: - "8080:80"` in `docker-compose.yml`) writes `iptables` `DOCKER` chain rules directly. This **completely bypasses `ufw default deny incoming`** and exposes the container to the public internet.
- **The Fix (Choose One or Both):**
  1. **Bind strictly to localhost:** Always use `127.0.0.1:8080:80` in `docker-compose.yml` or `docker run` so containers are reachable only through Nginx, Caddy, Cloudflare Tunnel, or Tailscale.
  2. **Harden `DOCKER-USER` / `ufw-docker`:** Place explicit drop rules in the `DOCKER-USER` iptables chain before permitting internal bridge traffic.

---

## 4. Alignment with Axiom Dual-Tier & Hardware Policy

- **Tier 1 (Multi-User / Public Apps):** Prefer **Vercel + Supabase** (managed edge TLS, zero raw VPS SSH/UFW maintenance) or **Cloudflare Tunnel** (zero open router/VPS ports).
- **Tier 2 (Private Homelab / Admin):** Restrict private dashboards, Syncthing, FileBrowser, and SSH exclusively to the **Tailscale WireGuard mesh** (`100.x.x.x`), avoiding public IPv4 exposure completely.
- **Workstation Guardrail:** Remember not to run heavy multi-container Docker Desktop stacks directly on the ASUS VivoBook (i3-8145U / 8GB RAM); apply these Docker rules on Linux servers, Ubuntu NAS nodes, or cloud VMs.

---

## 5. Related Tooling Note
- **Explainer Animation Tool:** `getkeyframes.com` (used by Speedy Devv to generate 3D/vector server diagrams, terminal overlays, and keyframed captions for technical videos).

## Related Standards
- [[VAULT_RULES|3-Pillar Governance Framework]]
- [[03 Resources/Network Engineering & Remote Tunneling Playbook|Network Engineering & Remote Tunneling Playbook]]
- [[03 Resources/Zero Trust Microservices Architecture - The Condo Security Model (mTLS, Gateways, OPA)|Zero Trust Microservices Architecture]]
