# Multi-Proxy VPN System — File Map

Risk ratings: **CRITICAL** = can break host network/security; **HIGH** = correctness or data risk; **MEDIUM** = fragile but contained; **LOW** = cosmetic/docs.

## Entry Points

| File | Lines | Risk | Purpose |
|------|-------|------|---------|
| `multi-vpn-proxy.sh` | 863 | CRITICAL | Main orchestrator. Discovers VPNs, starts/stops OpenVPN + microsocks, configures policy routing, runs tests. Contains `start`, `stop`, `status`, `test`, `spec` subcommands. |
| `setup.sh` | 381 | HIGH | Installer. Installs deps, creates directories/users, integrates credentials, deploys scripts to `/usr/local/bin`. |
| `config.yaml` | — | LOW | SDD spec-driven project config (proposal/specs/design/tasks/apply/verify/archive rules). |

## Core Scripts

| File | Lines | Risk | Purpose |
|------|-------|------|---------|
| `deployment/vpn-security-monitor.sh` | — | HIGH | Daemon: checks proxy connectivity + IP leaks every 45 s; restarts dead VPNs. |
| `deployment/vpn-monitor-control.sh` | — | MEDIUM | CLI wrapper: `status`, `start`, `stop`, `restart`, `logs`, `check_now`, `stats`. |
| `debugging/vpn-debug.sh` | — | LOW | Manual inspection: `status`, `logs`, `test` (tests proxies). |
| `testing/vpn-unit-test.sh` | — | MEDIUM | Automated test suite (7 sections, ~30+ checks). |
| `test-setup.sh` | 8 | LOW | Ad-hoc smoke test. |
| `test_ports.sh` | 5 | LOW | Quick port reachability loop. |
| `docker-test.sh` | 62 | MEDIUM | Docker mode verification script. |

## Docker Stack (v2 target)

| File | Lines | Risk | Purpose |
|------|-------|------|---------|
| `docker/Dockerfile` | 34 | HIGH | 2-stage Alpine 3.19 build; compiles microsocks from source; installs OpenVPN + tini. |
| `docker/docker-compose.yml` | 160 | HIGH | 12 services via YAML anchors; one VPN per container; healthchecks; memory limits. |
| `docker/entrypoint.sh` | 180 | HIGH | Container init: kill switch (iptables), OpenVPN lifecycle, microsocks start, signal cleanup. |

## Helper

| File | Lines | Risk | Purpose |
|------|-------|------|---------|
| `google_rotator.py` | 64 | LOW | Python helper (rotates proxies for Google requests? verify). |

## Documentation

| File | Lines | Risk | Purpose |
|------|-------|------|---------|
| `README.md` | 133 | LOW | Quick start, commands, troubleshooting. |
| `DOCUMENTATION.md` | 939 | LOW | Complete v2.0 reference: architecture, both modes, traffic flows, CLI, config, security monitoring, testing, install, known issues, troubleshooting, glossary. |
| `PRD.md` | 433 | LOW | v1 PRD: goals, architecture, 9 deep problems, failure chain, prioritized fixes, namespace rebuild proposal. |
| `prd-system-fixes.md` | 742 | LOW | v2 PRD: bash hardening roadmap + Docker containerization. |

## Key Functions in `multi-vpn-proxy.sh`

| Function | Line | Purpose |
|----------|------|---------|
| `discover_vpn_servers()` | 30 | **Hardcoded** list of 10 servers (`usa1`…`usa10`), ports 1080–1089, tables 100–109, tun0–tun9. Note: PRD says 12 VPNs (ports 1090–1091) — verify mismatch. |
| `load_active_config()` | 73 | Sources `credentials/vpn-config.conf` if present. |
| `save_active_config()` | 80 | Writes active config. |
| `get_vpn_gateway()` | 88 | **Fragile**: fixed `sleep 5`, greps log for `route_gateway`, falls back to `ip addr` peer parse, then hardcoded `10.96.0.1`. |
| `test_vpn_connectivity()` | 134 | curl-ifconfig through proxy. |
| `setup_vpn_proxy()` | 150 | Launches OpenVPN + microsocks per VPN; writes temp `.ovpn` with `route-nopull` + DNS pull-filter. Watch for duplicate `dev` block (PRD 4.9). |
| `configure_routing_v3()` | 301 | Adds `ip rule` uidrange + fwmark, table routes, mangles mark. |
| `cleanup_vpn()` | 336 | Removes per-VPN rules, routes, processes. Must NOT flush whole chains (PRD 4.1). |
| `show_status()` | 381 | Reports per-VPN status. |

## Key Functions in `setup.sh`

| Function | Line | Purpose |
|----------|------|---------|
| `detect_distro()` | 54 | Detects apt/dnf/pacman/apk. |
| `install_dependencies()` | 93 | Installs openvpn, microsocks, iptables, curl. `apt-get` made non-fatal (PRD 4.4). |
| `cleanup_system()` | 161 | Must use `seq 100 111`, not 100–105 (PRD 4.5); must NOT flush mangle OUTPUT. |
| `setup_directories()` | 193 | Creates log/run/config dirs. |
| `integrate_credentials()` | 215 | Copies `.ovpn`/credential files. |
| `create_users()` | 282 | Creates `vpnuser100`… UIDs `3000+i`. |
| `deploy_scripts()` | 303 | Copies scripts to `/usr/local/bin`. |

## Key Functions in `deployment/vpn-security-monitor.sh`

| Function | Line | Purpose |
|----------|------|---------|
| `discover_vpns()` | 25 | Reads `.ovpn` files — **VPN_DIR bug** (PRD 4.7: `/etc/protonvpn` vs `/usr/local/bin/ovpn`). |
| `get_real_ip()` / `get_proxy_ip()` | 46/52 | Baseline vs proxy IP (leak check). |
| `check_restart_cooldown()` | 59 | Prevents restart storms. |
| `restart_vpn_system()` / `restart_vpn_individual()` | 73/104 | Restart strategies. |
| `check_connectivity()` / `check_vpn_health()` | 125/170 | Probe logic. |
| `main()` | 219 | Daemon loop (~45 s). |

## External Dependencies

- `openvpn`, `microsocks`, `iptables`, `iproute2`, `curl`, `tini` (Docker), `docker`/`docker compose`.

## Configuration Files

- `credentials/vpn-config.conf` — active config sourced by `load_active_config()`.
- `/etc/iproute2/rt_tables` — routing table names (tables 100–111 must exist).
- `config.yaml` — SDD rules (not runtime).
