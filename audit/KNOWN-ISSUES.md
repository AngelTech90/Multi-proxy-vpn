# Multi-Proxy VPN System — Known Issues Summary

> Distilled from `PRD.md` (v1) and `DOCUMENTATION.md` (v2.0). Use as reference during audit.

---

## CRITICAL Issues (can break host OS network)

### 4.1 — `iptables -t mangle -F OUTPUT` (Nuclear Option)
- **Status:** Fixed (replaced with surgical `-D` per-UID deletes)
- **Impact:** Flushed entire mangle OUTPUT chain → Docker/systemd-networkd/WireGuard rules wiped → host network "up but dead"
- **Audit:** Verify NO `-F` on mangle OUTPUT in `multi-vpn-proxy.sh` or `setup.sh`

### 4.2 — OpenVPN DNS Hijacking
- **Status:** Fixed (`route-nopull` + `pull-filter ignore "dhcp-option DNS"`)
- **Impact:** Each VPN rewrites `/etc/resolv.conf` → last-writer-wins → dead DNS after any VPN drops
- **Audit:** Verify temp `.ovpn` has both directives; verify no script touches `/etc/resolv.conf` directly

### 4.3 — Route Leak into `main` Table
- **Status:** Fixed (`route-nopull` eliminates all pushed routes)
- **Impact:** Zombie routes in main table → progressive network degradation
- **Audit:** Verify `configure_routing_v3()` only adds routes to VPN-specific table

### 4.4 — `set -e` + Cleanup Sequence = Self-Destruction
- **Status:** Fixed (`apt-get` non-fatal with `|| log_warn`)
- **Impact:** `apt-get update` fails after cleanup breaks network → script dies → credentials never integrated
- **Audit:** Verify all `apt-get` calls have `|| log_warn` or equivalent

### 4.5 — Cleanup Range Desync
- **Status:** Fixed (extended loops to `seq 100 111`)
- **Impact:** Zombie `vpnuser` accounts (106–111), stale iptables marks, UID conflicts
- **Audit:** Verify `setup.sh` loops use `seq 100 111` and correct UID arithmetic

---

## HIGH Issues (correctness / reliability)

### 4.6 — Race Condition in Gateway Detection
- **Status:** Still needed (PRD Priority 2)
- **Impact:** Fixed `sleep 5` too short on slow systems → VPN "up" but traffic blackholed
- **Audit:** Verify `get_vpn_gateway()` uses polling loop with timeout, not fixed sleep

### 4.7 — Security Monitor Wrong `VPN_DIR`
- **Status:** Still needed (PRD Priority 2)
- **Impact:** `discover_vpns()` never finds `.ovpn` files → monitor uses hardcoded defaults
- **Audit:** Verify `VPN_DIR="/usr/local/bin/ovpn"` (not `/etc/protonvpn`)

### 4.8 — vpn-debug.sh Outdated VPN List
- **Status:** Still needed (PRD Priority 2)
- **Impact:** Tests wrong ports/countries → false confidence
- **Audit:** Verify debug tests all 12 VPNs with correct names

### 4.9 — Duplicate Block in `setup_vpn_proxy()`
- **Status:** Fixed (collapsed to single block)
- **Impact:** OpenVPN sees `dev` twice → undefined behavior
- **Audit:** Verify only one `dev tunX` line per temp `.ovpn`

---

## MEDIUM Issues (fragile but contained)

- **Gateway fallback `10.96.0.1`:** Almost certainly wrong → blackhole. Replace with validation.
- **Monitor restart storms:** Needs cooldown (exists) — verify it works.
- **Memory ceiling G10:** Verify Docker `mem_limit: 32m` per service.

---

## Architectural Gaps (PRD Section 7)

### Bash Mode → Docker Mode Migration
- **Goal:** Eliminate shared global state (iptables, resolv.conf, main routing table)
- **Approach:** One network namespace per VPN (container)
- **Audit:** Verify `docker/` stack fully implements this; verify `docker-compose.yml` has 12 services

### Missing: DNS State Save/Restore
- **Status:** Still needed (PRD Priority 3)
- **Impact:** If `/etc/resolv.conf` ever modified, no automatic restore
- **Audit:** Check for backup/restore logic

### Missing: PID-Based Kills (vs `pkill`)
- **Status:** Still needed (PRD Priority 3)
- **Impact:** `pkill openvpn` kills without graceful `--down` scripts
- **Audit:** Verify kills use PID files when available

### Missing: Pre-Start State Check
- **Status:** Still needed (PRD Priority 3)
- **Impact:** No detection of pre-existing conflicting iptables/ip rules
- **Audit:** Verify start checks for existing rules before applying

---

## ProtonVPN Free Tier Constraints

- 1 concurrent connection per account
- 12 slots = 6 accounts × 2 VPNs each
- Connections drop frequently → self-healing is mandatory
- DNS push must be ignored (handled by `route-nopull`)

---

## How to Use This List

1. **During audit:** For each issue, check if fix is present in code
2. **If fix present:** Mark ✅ in checklist
3. **If fix missing:** Mark ❌ and note as finding
4. **If partial:** Mark ⚠️ and specify what's missing