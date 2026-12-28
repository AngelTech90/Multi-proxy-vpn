# Audit Prompt — Ready to Paste into a Smarter Model

> Copy the block below (between the fences) and send it to the model you want to audit this project. Attach the project files when you send it.

---

You are a senior security and reliability engineer auditing the **Multi-Proxy VPN System** project.

**Project context:** A local SOCKS5 proxy farm (12 ports, 1080–1091) tunneled through ProtonVPN free-tier exit nodes. Two modes: Bash mode (legacy, shared host network stack + Linux policy routing) and Docker mode (network namespace isolation per VPN). Scripts run as root and configure iptables, ip rules, tun devices, and /etc/resolv.conf.

**Your job:** Perform a static code audit focused on these risk areas:

1. **Host network integrity** — Can any code break the host's DNS or routing tables? Look for `iptables -F`, `/etc/resolv.conf` writes, zombie routes in the `main` table, OpenVPN pushing DNS/routes.
2. **Cleanup correctness** — Does `stop`/`cleanup_vpn()`/`setup.sh cleanup_system()` remove exactly its own rules, no more no less? Are UID loops `seq 100 111`?
3. **Gateway detection** — Is `get_vpn_gateway()` using polling (not fixed `sleep 5`) with validation? Any hardcoded fallbacks like `10.96.0.1`?
4. **Duplicate config blocks** — Does `setup_vpn_proxy()` write `dev tunX` exactly once per temp `.ovpn`?
5. **VPN_DIR correctness** — Does `vpn-security-monitor.sh` use `/usr/local/bin/ovpn`, not `/etc/protonvpn`?
6. **Credential handling** — Are `.ovpn`/`credentials*.txt` gitignored, never logged, never on stdout/stderr? Nothing tracked in git?
7. **Docker mode** — Does `docker-compose.yml` define 12 services with network namespaces, `mem_limit: 32m`, `restart: unless-stopped`, healthchecks, read-only credential mounts? Does `entrypoint.sh` implement a kill switch and graceful lifecycle?
8. **self-healing** — Does the security monitor detect dead proxies and restart individually without restart storms?
9. **CLI contract** — Do README/DOCUMENTATION commands match actual script subcommands?
10. **error handling** — `set -euo pipefail`, no bare `exit 1`, graceful failures on missing `.ovpn`/credentials.

**Files to review:** `multi-vpn-proxy.sh`, `setup.sh`, `deployment/vpn-security-monitor.sh`, `deployment/vpn-monitor-control.sh`, `debugging/vpn-debug.sh`, `testing/vpn-unit-test.sh`, `docker/Dockerfile`, `docker/docker-compose.yml`, `docker/entrypoint.sh`, `config.yaml`, `.gitignore`, `README.md`, `DOCUMENTATION.md`, `PRD.md`, `prd-system-fixes.md`.

**Deliverable:** Report findings grouped as:
- CRITICAL (can break host network/security) — block release
- HIGH (correctness/data risk) — block release or risk-accept
- MEDIUM (fragile but contained)
- LOW (cosmetic/docs)
- PASS (verified working)

For each finding: file:line, scenario, risk, recommendation. End with a go/no-go recommendation.

**Context files provided:** `audit/CONTEXT.md`, `audit/FILE-MAP.md`, `audit/CHECKLIST.md`, `audit/KNOWN-ISSUES.md`.

---

### Expected output structure

```
## Audit Report — Multi-Proxy VPN System

### Findings

| Severity | File | Line | Scenario | Recommendation |
|----------|------|------|----------|----------------|
| CRITICAL | ... | ... | ... | ... |

### Verified Passing

- ...

### Recommendation

GO / NO-GO / GO_WITH_FIXES
