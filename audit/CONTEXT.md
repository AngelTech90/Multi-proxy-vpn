# Multi-Proxy VPN System — Audit Context

## Project Summary

**Name:** Multi-Proxy VPN System (v1.0 bash / v2.0 Docker)
**Type:** Network infrastructure tooling — local SOCKS5 proxy farm over OpenVPN
**Language:** Bash (primary), Python (helper), Docker/Alpine (v2)
**License:** See `LICENSE`

## What It Does

Exposes 12 independent SOCKS5 proxies on `127.0.0.1:1080`–`127.0.0.1:1091`, each tunneled through a different ProtonVPN free-tier exit node (USA, Netherlands, Switzerland, Mexico, Japan, Canada, plus US/MX/NL variants). Lets the host machine route specific applications through different VPN exit IPs without affecting the host's default internet.

## Operational Modes

| Mode | Status | Isolation mechanism |
|------|--------|---------------------|
| **Bash mode (v1)** | Legacy, fragile | Linux policy routing (RPDB): uidrange rules + iptables fwmark per VPN |
| **Docker mode (v2)** | Target architecture | One container per VPN with its own network namespace |

## Core Goals (G1–G10)

- **G1** — SOCKS5 proxies on `127.0.0.1:1080`–`1080:1091`
- **G2** — Each proxy exits a different VPN IP (different country/node)
- **G3** — Host default internet MUST NEVER be affected
- **G4** — Free only (ProtonVPN free accounts, OSS tooling)
- **G5** — Self-healing: detect failed tunnels, restart autonomously
- **G6** — Account rotation support for external tools
- **G7** — Zero cascading failures (Docker only)
- **G8** — No hand-managed kernel state (Docker only)
- **G9** — Single-command deploy on fresh machine (Docker)
- **G10** — 32 MB memory ceiling per VPN slot (Docker)

## Critical Constraints

1. **ProtonVPN free tier limits:** 1 concurrent connection per account; 12 slots need 6 accounts × 2 VPNs each.
2. **Host network integrity:** any bug here can break the host's DNS or routing tables (requires reboot).
3. **Credentials are secrets:** `credentials/` and `*.ovpn` are gitignored; audit must respect this.
4. **Root required:** scripts run as root (iptables, ip rules, tun devices, user creation).

## Known Failure Chain (summary — see KNOWN-ISSUES.md)

```
start → iptables -t mangle -F OUTPUT (wipes Docker/systemd marks)
     → OpenVPN dhcp-option DNS rewrites /etc/resolv.conf
     → VPN drops → dead routes in main table
     → stop → pkill openvpn → --down scripts never run → DNS dead
     → repeated damage accumulates → full reboot required
```

## Directory Layout

```
Multi-proxy-vpn/
├── multi-vpn-proxy.sh        # Main orchestrator (start/stop/status/test/spec)
├── setup.sh                  # Installer (full/install/cleanup)
├── config.yaml               # SDD project config (schema: spec-driven)
├── PRD.md                    # Product Requirements Document v1
├── prd-system-fixes.md       # PRD v2 — bash hardening + Docker containerization
├── DOCUMENTATION.md          # Complete documentation (v2.0)
├── credentials/              # .ovpn files + credentials*.txt (gitignored)
├── docker/                   # Dockerfile, docker-compose.yml, entrypoint.sh
├── deployment/               # Security monitor daemon + CLI control
├── debugging/                # vpn-debug.sh manual inspection tool
├── testing/                  # vpn-unit-test.sh test suite
└── audit/                    # This audit kit
```

## Audit Scope

**In scope:** All shell scripts, Docker files, configuration, documentation accuracy, credential handling, routing logic, failure modes.

**Out of scope:** ProtonVPN service behavior, hardware/OS kernel internals beyond scripted configuration.

## Assumptions for Auditor

- The auditor has no live system access; audit is static (code review) unless explicitly told otherwise.
- Credentials in `credentials/` are test data; do not flag their existence as a leak, but DO flag handling (permissions, logging, hardcoding).
- `credentials/` is gitignored — verify nothing sensitive is tracked in git.
