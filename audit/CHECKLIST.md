# Multi-Proxy VPN System — Audit Checklist

> Use Given/When/Then format. For each item: verify code satisfies the scenario. Mark ✅ pass, ❌ fail, ⚠️ partial, 🔍 needs investigation.

---

## 1. Network Isolation (G3 — Host internet NEVER affected)

| ID | Scenario | Status |
|----|----------|--------|
| NI-1 | **Given** a fresh host with Docker running, **When** `multi-vpn-proxy.sh start` runs, **Then** Docker container networking still works (no `iptables -F OUTPUT` wiping mangle rules). | |
| NI-2 | **Given** a fresh host, **When** `multi-vpn-proxy.sh start` runs, **Then** `systemd-resolved` / `NetworkManager` DNS resolution still works for host. | |
| NI-3 | **Given** VPNs running, **When** `multi-vpn-proxy.sh stop` runs, **Then** `/etc/resolv.conf` is restored to original state (or never modified). | |
| NI-4 | **Given** VPNs running, **When** any VPN crashes, **Then** no route to that VPN's gateway remains in `main` routing table. | |
| NI-5 | **Given** `configure_routing_v3()` runs, **Then** it uses `route-nopull` + `pull-filter ignore "dhcp-option DNS"` so OpenVPN never pushes routes/DNS to host. | |
| NI-6 | **Given** the system, **Then** no code uses `iptables -t mangle -F OUTPUT` or any `-F` on chains not owned by this project. | |

---

## 2. Credential Handling (G4 — Free only; no leaks)

| ID | Scenario | Status |
|----|----------|--------|
| CH-1 | **Given** `credentials/` contains `.ovpn` and `credentials*.txt`, **Then** all are listed in `.gitignore` and none are tracked. | |
| CH-2 | **Given** `integrate_credentials()` runs, **Then** it copies files without logging usernames/passwords. | |
| CH-3 | **Given** any script, **Then** no credential is ever written to stdout, stderr, log files, or environment variables visible to other users. | |
| CH-4 | **Given** Docker compose, **Then** credentials are mounted read-only and not baked into the image. | |

---

## 3. VPN Lifecycle & Routing (G1, G2, G5, G6)

| ID | Scenario | Status |
|----|----------|--------|
| VL-1 | **Given** `discover_vpn_servers()`, **Then** it returns 12 VPNs (ports 1080–1091, tables 100–111, tun0–tun11) matching PRD table. | |
| VL-2 | **Given** a discovered VPN, **When** `setup_vpn_proxy()` runs, **Then** it writes a temp `.ovpn` with `route-nopull`, `pull-filter ignore "dhcp-option DNS"`, and exactly one `dev tunX` line. | |
| VL-3 | **Given** a VPN connected, **Then** `configure_routing_v3()` adds: `ip rule uidrange`, `ip rule fwmark`, `ip route` in table, `iptables mangle MARK`. | |
| VL-4 | **Given** a VPN running, **When** `cleanup_vpn()` runs, **Then** it removes only that VPN's rules/routes/processes using surgical `-D` deletes. | |
| VL-5 | **Given** a VPN drops, **When** security monitor detects it, **Then** `restart_vpn_individual()` restarts only that VPN without affecting others. | |
| VL-6 | **Given** gateway detection, **Then** `get_vpn_gateway()` uses polling with timeout (not fixed `sleep 5`) and validates gateway is reachable before returning. | |

---

## 4. Docker Mode (G7, G8, G9, G10)

| ID | Scenario | Status |
|----|----------|--------|
| DM-1 | **Given** `docker-compose.yml`, **Then** it defines 12 warp+vpn pairs (warp1..warp12, vpn1..vpn12) each sharing a network namespace via `network_mode: service:warpX`. | ✅ |
| DM-2 | **Given** a container, **Then** `proton.sh` installs kill switch inside the netns: `iptables -P OUTPUT DROP`, allows lo, tun+, established, WireGuard mark 0xca6c, and Proton server IPs via wg0. | ✅ |
| DM-3 | **Given** a container, **Then** `proton.sh` starts OpenVPN over wg0, waits for tun0, replaces default route via tun0 (0.0.0.0/1 + 128.0.0.0/1), starts microsocks on 0.0.0.0:1080. | ✅ |
| DM-4 | **Given** `docker-compose.yml`, **Then** warp: `mem_limit: 16m`, proton: `mem_limit: 32m` (G10), both `restart: unless-stopped` with healthchecks (warp: wg handshake; proton: curl via socks5h). | ✅ |
| DM-5 | **Given** `docker-compose.yml`, **Then** credentials mounted read-only (`:ro`) from `./proton/slotX.ovpn` and `./proton/authX.txt`; no secrets baked into image. | ✅ |
| DM-6 | **Given** host, **Then** `docker compose up -d` starts all 24 containers (12 warp + 12 vpn) with zero host iptables/ip rules — all network changes confined to container netns. | ✅ |

---

## 5. Security Monitor (`vpn-security-monitor.sh`)

| ID | Scenario | Status |
|----|----------|--------|
| SM-1 | **Given** `discover_vpns()`, **Then** it uses correct `VPN_DIR` (`/usr/local/bin/ovpn`, not `/etc/protonvpn`). | |
| SM-2 | **Given** a proxy, **Then** `get_proxy_ip()` curls through SOCKS and compares to `get_real_ip()` to detect leaks. | |
| SM-3 | **Then** `check_restart_cooldown()` enforces minimum interval between restarts (prevents restart storm). | |
| SM-4 | **Then** daemon loop sleeps ~45 s between health checks. | |
| SM-5 | **Then** logs are structured and include timestamp, VPN name, status, IP. | |

---

## 6. Cleanup & Idempotency

| ID | Scenario | Status |
|----|----------|--------|
| CL-1 | **Given** `setup.sh full` runs twice, **Then** second run leaves no zombie users (UIDs 3100–3111), no stale ip rules, no stale iptables marks. | |
| CL-2 | **Given** `cleanup_system()`, **Then** loops use `seq 100 111` (not 100–105) and UID arithmetic is `$((3000 + i))`. | |
| CL-3 | **Given** `setup.sh`, **Then** `apt-get update/install` uses `|| log_warn` so failure doesn't abort via `set -e`. | |
| CL-4 | **Given** any `start` call on already-running system, **Then** it cleans up old state first (idempotent). | |

---

## 7. Debugging & Testing Tools

| ID | Scenario | Status |
|----|----------|--------|
| DT-1 | **Given** `vpn-debug.sh test`, **Then** it tests all 12 VPNs with correct country names (not `norway` for port 1082). | |
| DT-2 | **Given** `vpn-unit-test.sh`, **Then** it covers: prerequisites, config validation, VPN connectivity, routing table, firewall, process management. | |
| DT-3 | **Given** `docker-test.sh`, **Then** it validates Docker mode: container health, proxy connectivity, isolation. | |

---

## 8. Documentation Accuracy

| ID | Scenario | Status |
|----|----------|--------|
| DA-1 | **Given** `README.md`, **Then** commands match actual script subcommands. | |
| DA-2 | **Given** `DOCUMENTATION.md`, **Then** architecture diagrams match code (Bash + Docker). | |
| DA-3 | **Given** `PRD.md` known issues, **Then** all "Fix applied" items are verified in code. | |
| DA-4 | **Given** `config.yaml`, **Then** SDD rules reflect actual workflow. | |

---

## 9. Error Handling & Logging

| ID | Scenario | Status |
|----|----------|--------|
| EH-1 | **Then** all scripts use `set -euo pipefail`. | |
| EH-2 | **Then** errors use `log_error` with context; warnings use `log_warn`. | |
| EH-3 | **Then** no bare `exit 1` without explanation. | |
| EH-4 | **Then** logs go to `/var/log/protonvpn/` with rotation consideration. | |

---

## 10. Edge Cases

| ID | Scenario | Status |
|----|----------|--------|
| EC-1 | **Given** ProtonVPN free tier drops connection, **Then** OpenVPN reconnects (or monitor restarts it) without manual intervention. | |
| EC-2 | **Given** host reboots, **Then** systemd services (if any) or manual `start` restores all proxies. | |
| EC-3 | **Given** invalid `.ovpn` file, **Then** `discover_vpn_servers` skips it with warning, not crash. | |
| EC-4 | **Given** missing credentials file, **Then** setup fails gracefully with actionable message. | |

---

## How to Score

- **All ✅** — Release ready
- **Any ❌ on CRITICAL items (NI, CH, VL)** — Block release, fix first
- **Any ❌ on HIGH items (DM, SM, CL)** — Block until fixed or risk accepted
- **⚠️ / 🔍** — Document decision, track in audit log
