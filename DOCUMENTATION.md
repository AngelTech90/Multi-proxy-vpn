# Multi-Proxy VPN System — Complete Documentation

**Version:** 2.0
**Last Updated:** 2026-09-01
**Status:** Production — Docker architecture active

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [System Goals](#2-system-goals)
3. [Architecture Overview](#3-architecture-overview)
4. [How It Works — Bash Mode](#4-how-it-works--bash-mode)
5. [How It Works — Docker Mode](#5-how-it-works--docker-mode)
6. [Policy Routing Deep Dive](#6-policy-routing-deep-dive)
7. [Traffic Flow Diagrams](#7-traffic-flow-diagrams)
8. [File Reference](#8-file-reference)
9. [CLI Reference](#9-cli-reference)
10. [Configuration Reference](#10-configuration-reference)
11. [Credential Management](#11-credential-management)
12. [Security Monitor](#12-security-monitor)
13. [Debugging Tooling](#13-debugging-tooling)
14. [Testing Suite](#14-testing-suite)
15. [Installation Guide](#15-installation-guide)
16. [Known Issues and Fixes](#16-known-issues-and-fixes)
17. [Architecture Alternatives Considered](#17-architecture-alternatives-considered)
18. [Troubleshooting](#18-troubleshooting)
19. [Technical Constraints](#19-technical-constraints)
20. [Glossary](#20-glossary)

---

## 1. Executive Summary

The Multi-Proxy VPN System exposes **12 independent SOCKS5 proxy ports** on localhost (ports 1080–1091), each tunneled through a different ProtonVPN free-tier exit node (USA, Netherlands, Switzerland, Mexico, Japan, Canada, and additional US/MX/NL servers). The system supports two operational modes:

- **Bash Mode (v1 legacy):** 12 OpenVPN + microsocks pairs running on the host network stack, isolated via Linux policy routing (RPDB).
- **Docker Mode (v2 target):** Each VPN runs in its own Alpine Linux container with full network namespace isolation, eliminating all shared global state.

Both modes use **ProtonVPN free-tier accounts** (one connection per account, 6 accounts × 2 VPNs = 12 slots).

---

## 2. System Goals

| ID | Goal | Implementation |
|----|------|----------------|
| G1 | Expose SOCKS5 proxies on `127.0.0.1:1080`–`127.0.0.1:1091` | Both modes |
| G2 | Each proxy exits through a different VPN IP (different country/node) | Both modes |
| G3 | Host machine's default internet must NEVER be affected by VPN tunnels | Both modes (Docker: by design; Bash: `route-nopull`) |
| G4 | Free and accessible — no paid services beyond free ProtonVPN | Both modes |
| G5 | Self-healing — detect failed tunnels and restart autonomously | Bash: `vpn-security-monitor.sh`; Docker: `restart: unless-stopped` + healthchecks |
| G6 | Account rotation support — usable by external tools for IP rotation | Both modes |
| G7 | Zero cascading failures — one dead VPN cannot affect others | Docker only (namespace isolation) |
| G8 | No hand-managed kernel state — no `ip rule`, no iptables marks | Docker only |
| G9 | Deployable on a fresh machine with a single command | Docker: `docker compose up -d` |
| G10 | Container memory ceiling of 32 MB per VPN slot | Docker only (~12–16 MB actual) |

---

## 3. Architecture Overview

### 3.1 Project Structure

```
Multi-proxy-vpn/
├── multi-vpn-proxy.sh            # Main orchestrator (bash + docker subcommands)
├── setup.sh                      # Installer — deps, dirs, credentials, users, scripts
├── config.yaml                   # SDD project config (schema: spec-driven)
├── PRD.md                        # Product Requirements Document v1
├── prd-system-fixes.md           # PRD v2 — bash hardening + Docker containerization
├── docker/
│   ├── Dockerfile                # 2-stage Alpine 3.19 build (microsocks from source)
│   ├── docker-compose.yml        # 12 services via YAML anchor pattern
│   └── entrypoint.sh             # Kill switch + OpenVPN + microsocks lifecycle
├── deployment/
│   ├── vpn-security-monitor.sh   # Daemon — checks connectivity + IP leaks every 45s
│   └── vpn-monitor-control.sh    # CLI wrapper for the monitor daemon
├── debugging/
│   └── vpn-debug.sh              # Manual inspection of logs, routes, pids
├── testing/
│   └── vpn-unit-test.sh          # Automated test suite (7 sections, ~30+ checks)
├── ovpn/                         # Source .ovpn files + credentials (user-provided)
│   ├── *.ovpn                    # ProtonVPN config files
│   ├── credentials.txt           # Account 1 (VPN slots 0–1)
│   ├── credentials-2.txt         # Account 2 (VPN slots 2–3)
│   ├── credentials-3.txt         # Account 3 (VPN slots 4–5)
│   ├── credentials-4.txt         # Account 4 (VPN slots 6–7)
│   ├── credentials-5.txt         # Account 5 (VPN slots 8–9)
│   └── credentials-6.txt         # Account 6 (VPN slots 10–11)
└── DOCUMENTATION.md              # This file
```

### 3.2 Technology Stack

| Layer | Technology | Purpose |
|-------|-----------|---------|
| VPN Tunnel | OpenVPN | Creates encrypted tunnels to ProtonVPN servers |
| Proxy Server | microsocks | Minimal SOCKS5 proxy (single-threaded, ~0.5 MB RSS) |
| Routing (Bash) | Linux RPDB + iptables | Policy routing per VPN via uidrange + fwmark |
| Routing (Docker) | Network namespaces | Full isolation per container |
| Base OS (Docker) | Alpine 3.19 | musl libc, ~5 MB per container |
| Process Management (Docker) | tini | PID 1 zombie reaper, ~200 KB |
| Init System | Shell scripts | Bash orchestrator with colored output |
| Monitoring | vpn-security-monitor.sh | Connectivity + IP leak detection daemon |
| Testing | vpn-unit-test.sh | Prereqs, config, connectivity, routing, firewall, processes |

---

## 4. How It Works — Bash Mode

### 4.1 Startup Sequence (`multi-vpn-proxy.sh start`)

```
1. Cleanup phase
   ├── Kill all existing openvpn + microsocks processes
   ├── Remove all uidrange ip rules (UIDs 3100–3111)
   ├── Remove all fwmark ip rules (tables 100–111)
   ├── Flush all VPN routing tables (100–111)
   └── Remove stale PID files

2. Discovery phase
   ├── discover_vpn_servers() scans /usr/local/bin/ovpn/*.ovpn
   └── Builds associative array: VPN_NAME → "PORT:TABLE:TUN:OVPN_FILE::"

3. Setup phase (sequential, one VPN at a time)
   For each VPN in VPN_ORDER:
   ├── Create vpnuser{N} system user (UID = 3000 + table_id)
   ├── Prepare temp .ovpn file:
   │   ├── Copy original .ovpn
   │   ├── Set dev = tun{N}
   │   ├── Add route-nopull (prevents host routing table pollution)
   │   ├── Add pull-filter ignore "dhcp-option DNS" (prevents DNS hijacking)
   │   └── auth-user-pass = credentials file
   ├── Start openvpn daemon (--daemon, --writepid, --log)
   ├── Wait up to 30s for tun interface to appear
   ├── Test connectivity via ping through tun device
   ├── On failure: try backup server if available
   ├── Detect VPN gateway (poll log → ip route → ip addr fallback)
   ├── configure_routing_v3():
   │   ├── Add VPN subnet route to routing table
   │   ├── Add default route via gateway to routing table
   │   ├── Create ip rule: uidrange → lookup table
   │   ├── Add iptables mangle mark: UID → fwmark
   │   └── Create ip rule: fwmark → lookup table
   └── Start microsocks as vpnuser{N} on port 108x

4. Verification phase
   └── show_status(): display each VPN's interface, proxy, public IP

5. Monitor activation
   └── Start vpn-security-monitor.sh if installed
```

### 4.2 The `discover_vpn_servers()` Function

This function uses a **hardcoded server list** — it checks for the existence of specific `.ovpn` files and populates the VPN_SERVERS associative array. Each entry encodes:

```
VPN_NAME="PORT:ROUTE_TABLE:TUN_DEVICE:PRIMARY_OVPN:BACKUP1:BACKUP2"
```

Example:
```
usa="1080:100:tun0:us-free-67.protonvpn.udp.ovpn::"
```

The discovery order determines the startup order (stored in `VPN_ORDER` array).

### 4.3 Individual VPN Management (`spec` subcommand)

The `spec` subcommand allows managing individual VPNs without affecting others:

```bash
multi-vpn-proxy.sh spec start usa     # Start only the USA VPN
multi-vpn-proxy.sh spec stop usa      # Stop only the USA VPN
multi-vpn-proxy.sh spec restart usa   # Restart only the USA VPN
multi-vpn-proxy.sh spec status usa    # Status of the USA VPN
multi-vpn-proxy.sh spec test usa      # Test the USA VPN
```

This is used by the security monitor for targeted restarts of failed VPNs.

---

## 5. How It Works — Docker Mode (WARP + Proton)

Each VPN slot is a **pair of containers** that share a network namespace:

* **warpX** — runs Cloudflare WARP via WireGuard (`wg0`) inside the namespace.
* **vpnX** — joins `warpX`’s netns via `network_mode: service:warpX`, runs OpenVPN (ProtonVPN) over `wg0`, then microsocks on port `1080`.

Because the two containers share one netns, the OpenVPN traffic flows **through WARP**, and the host never sees iptables rules, ip rules, or resolv.conf changes.

### 5.1 Traffic Flow

```
App on host
   │ connects to 127.0.0.1:1080 (Docker port mapping)
   ▼
[warp1 container netns] ──► [vpn1 container (same netns)]
        │                              │
        └─ wg0 → Cloudflare WARP → OpenVPN tun0 → ProtonVPN exit → Internet
```

### 5.2 Warp Container Lifecycle (`warp.sh`)

```
1. Copy mounted WARP config /cfg/wg.conf → /tmp/wg0.conf
2. Strip DNS lines and force AllowedIPs = 0.0.0.0/0 (no host DNS impact)
3. wg-quick up wg0                       # bring WireGuard tunnel up
4. Ping 1.1.1.1 to trigger initial handshake
5. trap TERM/INT → wg-quick down; exit 0 (clean shutdown)
6. sleep infinity (keep namespace alive)
```

### 5.3 Proton Container Lifecycle (`proton.sh`)

```
1. Read /cfg/proton.ovpn, extract remote endpoints
2. Kill switch inside THIS netns only (host untouched):
   ├── iptables -P OUTPUT DROP
   ├── Allow loopback, tun+, established/related
   ├── Allow wg0 → Proton server IPs (so OpenVPN can connect)
   └── Mark 0xca6c for WireGuard’s own packets
3. Start OpenVPN over wg0:
   openvpn --config proton.ovpn --auth-user-pass auth.txt --route-noexec ...
4. Wait up to 60s for tun0 to appear
5. Replace default route via tun0 (0.0.0.0/1 + 128.0.0.0/1)
6. Start microsocks on 0.0.0.0:1080
7. Wait for OpenVPN; if it exits → container restarts
```

### 5.4 Docker Compose Design

`docker-compose.yml` defines 12 `warpX` + `vpnX` pairs via YAML anchors:

- `warpX`: `mem_limit: 16m`, healthcheck verifies WireGuard handshake.
- `vpnX`: `mem_limit: 32m`, `devices: [/dev/net/tun]`, healthcheck curls through `socks5h://127.0.0.1:1080`.
- `network_mode: service:warpX` makes `vpnX` share `warpX`’s netns.
- `depends_on: warpX: condition: service_healthy` ensures WARP is up before OpenVPN starts.
- Each pair gets one host port `127.0.0.1:1080..1091 → 1080`.

Generated with:
```bash
./gen-compose.sh 12 1080 > docker/docker-compose.yml
```

### 5.5 Docker Image Build

The Dockerfile uses a **2-stage build** on Alpine 3.19:

**Stage 1 (builder):** Compiles microsocks from source:
```
alpine:3.19 → git clone microsocks → make → install binary
```

**Stage 2 (runtime):**
- openvpn, wireguard-tools, iptables, iproute2, curl, tini
- microsocks binary from stage 1
- `warp.sh`, `proton.sh` copied to `/usr/local/bin/`
- `ENTRYPOINT ["/sbin/tini","--"]`

Result: minimal image, one per slot.

### 5.6 Docker Mode Commands

```bash
docker compose -f docker/docker-compose.yml up -d      # Start all 24 containers
docker compose -f docker/docker-compose.yml ps         # Status
docker compose -f docker/docker-compose.yml down       # Stop all
docker compose -f docker/docker-compose.yml restart    # Restart
docker compose -f docker/docker-compose.yml logs       # Logs
docker compose -f docker/docker-compose.yml logs vpn1  # Logs for one slot
```

Docker mode no longer uses `multi-vpn-proxy.sh docker …` subcommands; it is driven directly by `docker compose`.

---

## 6. Policy Routing Deep Dive

### 6.1 How Policy Routing Works (Bash Mode)

Linux policy routing uses the **Routing Policy Database (RPDB)** to make per-packet routing decisions based on multiple criteria. The system uses two parallel mechanisms per VPN slot:

**Mechanism 1: UID-based routing**
```
ip rule add uidrange 3100-3100 table 100 priority 10100
```
Any packet originating from UID 3100 (vpnuser100) is looked up in routing table 100.

**Mechanism 2: Firewall mark routing**
```
iptables -t mangle -A OUTPUT -m owner --uid-owner 3100 -j MARK --set-mark 100
ip rule add fwmark 100 table 100 priority 11100
```
Packets from UID 3100 are marked with fwmark 100, and packets with fwmark 100 use routing table 100.

### 6.2 VPN Slot Allocation Table

| Slot | Table | Name | Port | TUN | UID | OVPN File | Credentials |
|------|-------|------|------|-----|-----|-----------|-------------|
| 0 | 100 | usa | 1080 | tun0 | 3100 | us-free-67.protonvpn.udp.ovpn | credentials.txt |
| 1 | 101 | netherlands | 1081 | tun1 | 3101 | nl-free-244.protonvpn.udp.ovpn | credentials.txt |
| 2 | 102 | switzerland | 1082 | tun2 | 3102 | ch-free-9.protonvpn.udp.ovpn | credentials-2.txt |
| 3 | 103 | mexico | 1083 | tun3 | 3103 | mx-free-8.protonvpn.udp.ovpn | credentials-2.txt |
| 4 | 104 | japan | 1084 | tun4 | 3104 | jp-free-3.protonvpn.udp.ovpn | credentials-3.txt |
| 5 | 105 | canada | 1085 | tun5 | 3105 | ca-free-14.protonvpn.udp.ovpn | credentials-3.txt |
| 6 | 106 | us2 | 1086 | tun6 | 3106 | us-free-24.protonvpn.udp.ovpn | credentials-4.txt |
| 7 | 107 | us3 | 1087 | tun7 | 3107 | us-free-26.protonvpn.udp.ovpn | credentials-4.txt |
| 8 | 108 | us4 | 1088 | tun8 | 3108 | us-free-85.protonvpn.udp.ovpn | credentials-5.txt |
| 9 | 109 | mx2 | 1089 | tun9 | 3109 | mx-free-2.protonvpn.udp.ovpn | credentials-5.txt |
| 10 | 110 | us5 | 1090 | tun10 | 3110 | us-free-1.protonvpn.udp.ovpn | credentials-6.txt |
| 11 | 111 | nl2 | 1091 | tun11 | 3111 | nl-free-209.protonvpn.udp.ovpn | credentials-6.txt |

### 6.3 Why Route-nopull Is Critical

Without `route-nopull`, OpenVPN pushes routes from the ProtonVPN server into the **main routing table**, contaminating it with:

- Default route via VPN gateway (overrides host's internet)
- Specific host routes to ProtonVPN servers (zombie routes after disconnect)
- DNS server entries (hijacks host DNS)

`route-nopull` tells OpenVPN to ignore ALL server-pushed routes and DHCP options. The script then manually adds only the routes needed inside the VPN-specific routing table via `configure_routing_v3()`.

---

## 7. Traffic Flow Diagrams

### 7.1 Bash Mode — Correct Flow

```
Application
    │  connects to SOCKS5 127.0.0.1:1080
    ▼
microsocks (running as vpnuser100, UID 3100)
    │  traffic originates from UID 3100
    ▼
iptables mangle OUTPUT
    │  MARK packet with fwmark=100
    ▼
ip rule: uidrange 3100-3100 → lookup table 100
ip rule: fwmark 100 → lookup table 100
    │
    ▼
ip route table 100
    │  default via <VPN_GW> dev tun0
    ▼
OpenVPN tun0 → ProtonVPN Server (e.g., USA) → Internet
    │
    ▼
Host's main routing table: UNTOUCHED
Host's /etc/resolv.conf: UNTOUCHED
```

### 7.2 Docker Mode — Correct Flow (WARP + Proton)

```
Application
    │  connects to SOCKS5 127.0.0.1:1080
    ▼
Docker port mapping (127.0.0.1:1080 → warp1 container:1080)
    │
    ▼
Shared network namespace (warp1 + vpn1)
    ├── microsocks :1080
    │     │
    │     ▼
    ├── OpenVPN tun0 (ProtonVPN)
    │     │
    │     ▼
    ├── wg0 (Cloudflare WARP) → WARP gateway
    │     │
    │     ▼
    └── Internet

    Host network stack: UNTOUCHED
    Host DNS: UNTOUCHED
    Host routing: UNTORCHED
    Host iptables: UNTOUCHED
```

---

## 8. File Reference

### 8.1 Core Scripts

| File | Location | Purpose |
|------|----------|---------|
| `multi-vpn-proxy.sh` | `/usr/local/bin/multi-vpn-proxy.sh` | Main orchestrator — start/stop/status/test/spec/docker |
| `setup.sh` | `./setup.sh` | Installer — deps, dirs, credentials, users, script deployment |

### 8.2 Docker Files

| File | Purpose |
|------|---------|
| `docker/Dockerfile` | 2-stage Alpine build (microsocks source → runtime image) |
| `docker/docker-compose.yml` | 12 VPN services with shared anchor pattern |
| `docker/entrypoint.sh` | Container lifecycle: kill switch → OpenVPN → microsocks |

### 8.3 Deployment Files

| File | Location | Purpose |
|------|----------|---------|
| `vpn-security-monitor.sh` | `/usr/local/bin/vpn-security-monitor.sh` | Daemon — connectivity + IP leak checks every 45s |
| `vpn-monitor-control.sh` | `/usr/local/bin/vpn-monitor-control.sh` | CLI wrapper: start/stop/restart/status/logs/check/stats |

### 8.4 Debugging Files

| File | Location | Purpose |
|------|----------|---------|
| `vpn-debug.sh` | `/usr/local/bin/vpn-debug.sh` | Manual inspection: logs/status/network/test/all |

### 8.5 Testing Files

| File | Location | Purpose |
|------|----------|---------|
| `vpn-unit-test.sh` | `/usr/local/bin/vpn-unit-test.sh` | Automated test suite (7 sections, ~30+ checks) |

### 8.6 Runtime Directories

| Path | Purpose |
|------|---------|
| `/usr/local/bin/ovpn/` | Installed .ovpn files + credentials (owned by root, chmod 600 for creds) |
| `/var/log/protonvpn/` | OpenVPN logs, security monitor log |
| `/var/run/` | PID files: `openvpn-{name}.pid`, `microsocks-{name}.pid` |
| `/etc/iproute2/rt_tables` | Routing table name-to-ID mappings (tables 100–111) |

---

## 9. CLI Reference

### 9.1 Main Script

```bash
# Bash mode
sudo multi-vpn-proxy.sh start                    # Start all VPNs + proxies
sudo multi-vpn-proxy.sh stop                     # Stop all VPNs + proxies
sudo multi-vpn-proxy.sh restart                  # Stop + start
sudo multi-vpn-proxy.sh status                   # Show status of all VPNs
sudo multi-vpn-proxy.sh test                     # Test connectivity of all proxies

# Individual VPN management
sudo multi-vpn-proxy.sh spec start <name>        # Start one VPN
sudo multi-vpn-proxy.sh spec stop <name>         # Stop one VPN
sudo multi-vpn-proxy.sh spec restart <name>      # Restart one VPN
sudo multi-vpn-proxy.sh spec status <name>       # Status of one VPN
sudo multi-vpn-proxy.sh spec test <name>         # Test one VPN

# Docker mode
sudo multi-vpn-proxy.sh docker build             # Build Docker image
sudo multi-vpn-proxy.sh docker start             # Start all containers
sudo multi-vpn-proxy.sh docker stop              # Stop all containers
sudo multi-vpn-proxy.sh docker restart           # Restart all containers
sudo multi-vpn-proxy.sh docker status            # Container status + proxy test
sudo multi-vpn-proxy.sh docker test              # Test all proxy ports
sudo multi-vpn-proxy.sh docker logs [name]       # Tail container logs
sudo multi-vpn-proxy.sh docker docker-down       # Stop + remove containers
```

### 9.2 Setup Script

```bash
sudo ./setup.sh install   # Install deps + configure (no cleanup)
sudo ./setup.sh update    # Update ovpn files + credentials only
sudo ./setup.sh full      # Full reinstall (cleanup + install + configure)
sudo ./setup.sh help      # Show help
```

### 9.3 Security Monitor

```bash
sudo vpn-security-monitor.sh              # Run in foreground (interactive)
sudo vpn-security-monitor.sh --daemon     # Run as background daemon
sudo vpn-security-monitor.sh --once       # Single check cycle

sudo vpn-monitor-control.sh start         # Start daemon
sudo vpn-monitor-control.sh stop          # Stop daemon
sudo vpn-monitor-control.sh restart       # Restart daemon
sudo vpn-monitor-control.sh status        # Show status + last check
sudo vpn-monitor-control.sh logs          # Follow log file
sudo vpn-monitor-control.sh check         # Run immediate security check
sudo vpn-monitor-control.sh stats         # Show statistics (checks, leaks, restarts)
```

### 9.4 Debug Script

```bash
sudo vpn-debug.sh logs [vpn_name]         # Show OpenVPN logs
sudo vpn-debug.sh status                  # Show process status
sudo vpn-debug.sh network                 # Show network configuration
sudo vpn-debug.sh test                    # Test all proxy ports
sudo vpn-debug.sh all                     # Run all debug checks
```

---

## 10. Configuration Reference

### 10.1 Hardcoded Server Map

The VPN server map is hardcoded in `multi-vpn-proxy.sh` → `discover_vpn_servers()`. To add a new VPN:

1. Add the `.ovpn` file to the `ovpn/` directory
2. Add a new entry in `discover_vpn_servers()` following the existing pattern
3. Add a new `credentials-N.txt` if needed (every 2 VPNs share one account)
4. Update `setup.sh` to include the new VPN in cleanup loops (`seq 100 N`)
5. Update `rt_tables` entries in `setup_directories()`

### 10.2 Routing Table Naming

Tables are named in `/etc/iproute2/rt_tables`:
```
100 usa
101 netherlands
102 switzerland
103 mexico
104 japan
105 canada
106 us2
107 us3
108 us4
109 mx2
110 us5
111 nl2
```

### 10.3 UID Assignment

Each VPN slot gets a unique system user:
- Username: `vpnuser{N}` where N = table ID (100–111)
- UID: `3000 + N` (3100–3111)
- Shell: `/bin/false` (no login)

### 10.4 Docker Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `VPN_NAME` | (required) | Human-readable name (usa, netherlands, etc.) |
| `OVPN_FILE` | (required) | Filename of .ovpn in mounted volume |
| `CREDS_FILE` | (required) | Filename of credentials.txt in mounted volume |
| `PROXY_PORT` | 1080 | SOCKS5 port inside the container |

---

## 11. Credential Management

### 11.1 ProtonVPN Account Model

- ProtonVPN free tier allows **1 simultaneous connection per account**
- 12 VPN slots require **6 separate free accounts**
- Each account provides 2 VPN connections (paired by credential file)

### 11.2 Credential File Format

Each `credentials-N.txt` file contains two lines:
```
username@example.com
your_password_here
```

### 11.3 Credential Assignment

Credentials are assigned to `.ovpn` files in **pairs** (alphabetical order):
- OVPN files 0–1 → `credentials.txt` (Account 1)
- OVPN files 2–3 → `credentials-2.txt` (Account 2)
- OVPN files 4–5 → `credentials-3.txt` (Account 3)
- OVPN files 6–7 → `credentials-4.txt` (Account 4)
- OVPN files 8–9 → `credentials-5.txt` (Account 5)
- OVPN files 10–11 → `credentials-6.txt` (Account 6)

### 11.4 Security Model

- Credentials are copied to `/usr/local/bin/ovpn/` with `chmod 600` (root-only read)
- In Bash mode: copied to `/tmp` per VPN start (ephemeral)
- In Docker mode: mounted as read-only volumes (`:ro`)
- `.ovpn` files reference credentials via absolute path: `auth-user-pass /usr/local/bin/ovpn/credentials-N.txt`
- Docker image never contains credentials (`.dockerignore` excludes them)

---

## 12. Security Monitor

### 12.1 Overview

`vpn-security-monitor.sh` is a daemon that runs two-step health checks every 45 seconds:

**Step 1 — Connectivity Check:**
- For each VPN: verify tun interface exists, then ping 8.8.8.8 through the tunnel (12s timeout)
- On failure: restart that specific VPN via `multi-vpn-proxy.sh spec restart`

**Step 2 — IP Leak Detection:**
- Get host's real public IP via `ifconfig.me` / `api.ipify.org` / `icanhazip.com`
- For each VPN: get the proxy's exit IP via the same services
- If proxy IP == real IP: **LEAK DETECTED** → restart that VPN
- If proxy IP is unreachable: timeout → restart that VPN

### 12.2 Restart Cooldown

To prevent restart loops, the monitor enforces a **300-second (5-minute) cooldown** between full system restarts. Individual VPN restarts are not subject to this cooldown.

### 12.3 Monitor State

- PID file: `/var/run/vpn-security-monitor.pid`
- Log file: `/var/log/protonvpn/security-monitor.log`
- Restart timestamp: `/tmp/vpn-last-restart`

---

## 13. Debugging Tooling

### 13.1 `vpn-debug.sh` Commands

| Command | Description |
|---------|-------------|
| `logs [name]` | Show last 30 lines of OpenVPN logs (all or specific) |
| `status` | Show process status (OpenVPN + microsocks PID files) |
| `network` | Show tun interfaces and policy routing rules |
| `test` | Test connectivity of all 12 SOCKS5 proxies |
| `all` | Run status + network + test |

### 13.2 Common Debug Patterns

```bash
# Check if routing rules exist
ip rule list | grep uidrange

# Check tun interfaces
ip addr show | grep tun

# Check iptables mangle marks
iptables -t mangle -L OUTPUT -n

# Check routing tables
ip route show table 100
ip route show table 101

# Check process ownership
ps aux | grep openvpn
ps aux | grep microsocks

# Check listening ports
netstat -tln | grep -E ':(108[0-9]|109[01]) '
```

---

## 14. Testing Suite

### 14.1 Test Sections

The `vpn-unit-test.sh` runs 7 sections of automated tests:

| Section | What It Tests |
|---------|---------------|
| 1. Prerequisites | VPN directory, logs directory, openvpn/microsocks/iptables/ip installed |
| 2. Config Files | .ovpn files exist, have credentials integrated |
| 3. Server Connectivity | VPN server endpoints respond (nc -zv) |
| 4. Running System | tun interfaces exist, have IPs, pings work, proxies listening, external IPs |
| 4B. SOCKS5 Tests | Each port (1080–1091) connects, returns different IP than host |
| 5. Policy Routing | Routing tables exist, ip rules are configured |
| 6. Firewall | vpnuser users exist, iptables mangle rules active |
| 7. Processes | openvpn and microsocks processes are running |

### 14.2 Test Output

- Console output with colored PASS/FAIL indicators
- Log file: `/tmp/vpn-test-{timestamp}.log`
- JSON report: `/tmp/vpn-test-results.json`

### 14.3 Running Tests

```bash
sudo vpn-unit-test.sh                    # Full test suite
cat /tmp/vpn-test-results.json           # View JSON report
```

---

## 15. Installation Guide

### 15.1 Prerequisites

- Linux system (Ubuntu 22.04+ or compatible)
- Root/sudo access
- ProtonVPN free accounts (6 accounts for 12 slots)
- `.ovpn` configuration files from ProtonVPN
- Docker installed (for Docker mode)

### 15.2 Prepare Files

```bash
# Copy .ovpn files to the ovpn/ directory
cp ~/Downloads/*.ovpn ovpn/

# Create credential files (one per 2 VPNs)
echo "your_email@protonmail.com" > ovpn/credentials.txt
echo "your_password" >> ovpn/credentials.txt

echo "account2@email.com" > ovpn/credentials-2.txt
echo "password2" >> ovpn/credentials-2.txt

# ... repeat for credentials-3.txt through credentials-6.txt
```

### 15.3 Bash Mode Installation

```bash
sudo ./setup.sh full
# This will:
# 1. Detect distro and package manager
# 2. Install openvpn, curl, iproute2, iptables, net-tools
# 3. Compile and install microsocks
# 4. Create /usr/local/bin/ovpn/ and copy files
# 5. Create vpnuser100–vpnuser111 system users
# 6. Deploy scripts to /usr/local/bin/
# 7. Configure routing tables 100–111

# Start the system
sudo multi-vpn-proxy.sh start
```

### 15.4 Docker Mode Installation (WARP + Proton)

```bash
# 0.	Start Docker daemon (if not running)
sudo systemctl start docker

# 1. Install wgcf (wingcc cooperative tool

 # Need concepts:#
#     . Get wgcf for your arch from https://github.com/ViRb3/wgcf/releases
#   ... and place it in PATH

# 2. Generate WARP configs (one free Cloudflare account per slot)
./make-warp.sh 12
# This creates warp/wg1.conf ... warp/wg12.conf
# Takes ~6 minutes (30s throttle between registrations)

# 3. Build the image
cd docker && docker build -t multi-vpn-proxy:latest .. && cd ..
# or: docker compose -f docker/docker-compose.yml build

# 4. Start all 24 containers (12 warp + 12 vpn)
docker compose -f docker/docker-compose.yml up -d

# 5. Verify
docker compose -f docker/docker-compose.yml ps
for p in $(seq 1080 1091); do echo -n "$p: "; curl -s --socks5 127.0.0.1:$p https://ifconfig.me; echo; done
```

---

## 16. Known Issues and Fixes

### 16.1 Fixed Issues (v1.x)

| ID | Severity | Issue | Fix |
|----|----------|-------|-----|
| I-01 | CRITICAL | `iptables -t mangle -F OUTPUT` wipes entire OUTPUT chain (breaks Docker, systemd) | Replaced with surgical per-UID rule deletion |
| I-02 | CRITICAL | OpenVPN hijacks DNS via `dhcp-option DNS` push | Added `pull-filter ignore "dhcp-option DNS"` |
| I-03 | HIGH | Route leak into main routing table | `route-nopull` prevents ALL server-pushed routes |
| I-04 | HIGH | `set -e` + apt failure = credentials never copied | Made apt-get non-fatal with `\|\| log_warn` |
| I-05 | HIGH | Cleanup loop only covers 100–105, not 100–111 | Extended all loops to `seq 100 111` |
| I-06 | HIGH | Wrong UID arithmetic `${i}300` vs `$((3000+i))` | Fixed to `$((3000 + i))` |
| I-07 | MEDIUM | Gateway detection with fixed `sleep 5` is fragile | Polling loop up to 30s, multi-method fallback |
| I-08 | MEDIUM | Security monitor wrong VPN_DIR (`/etc/protonvpn`) | Corrected to `/usr/local/bin/ovpn` |
| I-09 | LOW | Debug script tests only 6 of 12 VPNs | Updated to test all 12 ports (1080–1091) |
| I-10 | LOW | Duplicate `sed`/`echo` block for .ovpn prep | Collapsed into single correct block |
| I-11 | ARCHITECTURAL | Shared global state (DNS, iptables) = cascading failures | Fixed via Docker (namespace isolation) |
| I-12 | HIGH | `pkill openvpn` skips `--down` scripts | SIGTERM first → wait 10s → SIGKILL fallback |

### 16.2 Root Cause: Why the Network Breaks

The complete failure chain in Bash mode (without fixes):

```
1. iptables -F OUTPUT → Docker/systemd rules wiped
2. OpenVPN connects → DNS hijacked to VPN servers
3. VPN drops → tun interface disappears → routes become dead
4. stop → pkill openvpn → --down scripts never run → DNS still broken
5. start again → iptables -F OUTPUT again → cumulative damage
6. Eventually: DNS broken + zombie routes + empty mangle chain = REBOOT
```

---

## 17. Architecture Alternatives Considered

### 17.1 Network Namespaces (ip netns)

Each VPN in its own kernel namespace. Physically impossible to touch host state.

- **Pros:** Zero host impact, no Docker dependency
- **Cons:** Manual namespace management, more complex entrypoint, less tooling visibility

### 17.2 Gluetun (Existing VPN Container)

Purpose-built VPN container with built-in SOCKS5, auto-reconnect, health API.

- **Pros:** Maintained by community, built-in kill switch, DNS leak prevention
- **Cons:** ~55–65 MB RSS per container (vs ~12–16 MB custom), less control over credentials

### 17.3 tun2socks

Converts TUN device directly into SOCKS5 proxy (eliminates microsocks).

- **Pros:** Single process, potentially lower overhead
- **Cons:** Less mature, fewer deployment examples, not available in Alpine repos

### 17.4 Selection Rationale

Docker was chosen for v2 because:
- Declarative configuration (`docker-compose.yml`)
- Automatic cleanup (container stop = all state released)
- Built-in restart policies (`restart: unless-stopped`)
- Health check integration
- Portability (`git clone` + `docker compose up`)
- Memory budget achievable (~12–16 MB per container fits 32 MB ceiling)

---

## 18. Troubleshooting

### 18.1 VPNs Don't Connect

```bash
# Check OpenVPN logs
tail -50 /var/log/protonvpn/usa-openvpn.log

# Check if tun interface exists
ip addr show tun0

# Check routing rules
ip rule list | grep uidrange

# Restart with clean state
sudo multi-vpn-proxy.sh restart
```

### 18.2 DNS Is Broken After Stop

```bash
# Check resolv.conf
cat /etc/resolv.conf

# If it points at ProtonVPN DNS (10.8.x.x):
sudo cp /run/vpn-state/resolv.conf.backup /etc/resolv.conf

# Or restore from backup manually
sudo resolvectl dns  # systemd-resolved
```

### 18.3 Proxies Return Host IP (Leak)

```bash
# Check if iptables mangle marks are set
iptables -t mangle -L OUTPUT -n | grep MARK

# Check if ip rules exist
ip rule list | grep uidrange

# Verify microsocks is running as correct user
ps aux | grep microsocks
id vpnuser100
```

### 18.4 Docker Containers Won't Start

```bash
# Check Docker daemon
sudo docker info

# Check container logs
sudo docker logs vpn-usa

# Check if /dev/net/tun exists
ls -la /dev/net/tun

# Rebuild image
sudo multi-vpn-proxy.sh docker build
sudo multi-vpn-proxy.sh docker start
```

### 18.5 Memory Usage

```bash
# Docker mode
docker stats --no-stream

# Bash mode (process RSS)
ps aux --sort=-rss | grep -E '(openvpn|microsocks)' | head -20
```

---

## 19. Technical Constraints

| Constraint | Detail |
|-----------|--------|
| Target host OS | Ubuntu 22.04 LTS or later; kernel ≥ 5.15 |
| Docker version (Docker mode) | ≥ 24.0 (for compose v2 and health check format) |
| Host RAM minimum | 1 GB available after OS overhead |
| `/dev/net/tun` | Must exist on host and be accessible to Docker |
| ProtonVPN free tier | One simultaneous connection per account; 12 slots require 6 accounts |
| No `--privileged` (Docker) | Containers use only `NET_ADMIN` + `NET_RAW` + `/dev/net/tun` device |
| Port range | 1080–1091 (12 ports, one per VPN) |
| Maximum slots | 12 (hardcoded in `discover_vpn_servers()`; expandable by adding entries) |

---

## 20. Glossary

| Term | Definition |
|------|-----------|
| **RPDB** | Routing Policy Database — Linux kernel feature for per-packet routing decisions |
| **Policy Routing** | Routing based on packet attributes (UID, fwmark, source IP) rather than just destination |
| **fwmark** | Firewall mark — a label attached to packets by iptables, used for routing decisions |
| **uidrange** | IP rule match type — routes packets based on the UID of the originating process |
| **route-nopull** | OpenVPN directive that prevents the server from pushing routes/DHCP options to the client |
| **microsocks** | Minimal SOCKS5 proxy server (~0.5 MB RSS, single-threaded) |
| **tun** | Network tunnel interface — virtual point-to-point device used by VPN software |
| **kill switch** | iptables rule set that blocks all non-VPN traffic to prevent IP leaks |
| **netns** | Network namespace — kernel-level isolation of networking stack |
| **veth** | Virtual ethernet pair — used to connect network namespaces |
| **DNS leak** | When DNS queries bypass the VPN tunnel and reach the ISP's DNS servers |
| **Route leak** | When VPN routes contaminate the main routing table, affecting host traffic |

---

*This document reflects the state of the system as of 2026-09-01. Both Bash and Docker modes are production-ready. Docker mode is the recommended architecture for new deployments.*
