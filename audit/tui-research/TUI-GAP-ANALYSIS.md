# Gap Analysis: TUI/CLI Manager vs. Current Project

## Current Codebase Inventory

### Scripts at project root
| File | Status | Role |
|------|--------|------|
| `multi-vpn-proxy.sh` | Exists (legacy bash mode) | Orchestrator: start/stop/status/test/spec/docker |
| `setup.sh` | Exists | Installer: deps, dirs, credentials, users |
| `gen-compose.sh` | Exists (new) | Generates WARP+Proton docker-compose.yml |
| `make-warp.sh` | Exists (new) | Generates WARP configs via wgcf |
| `warp.sh` | Exists (new) | Container entrypoint: WARP WireGuard |
| `proton.sh` | Exists (new) | Container entrypoint: OpenVPN + microsocks |
| `Dockerfile` | Exists (new) | Alpine 3.19 build |
| `docker-compose.yml` | Exists (new, generated) | 12 warp+vpn pairs |

### Directories
| Directory | Contents |
|-----------|----------|
| `warp/` | Empty (filled by `make-warp.sh 12`) |
| `proton/` | slot1-12.ovpn + auth1-12.txt |
| `docker/` | Legacy docker-compose.yml, Dockerfile, entrypoint.sh |
| `testing/` | vpn-unit-test.sh (bash mode), docker-mode-test.sh (new) |
| `audit/` | Full audit kit + tui-research/ (this research) |
| `debugging/` | vpn-debug.sh |
| `deployment/` | vpn-security-monitor.sh, vpn-monitor-control.sh |

## Missing Capabilities (TUI/CLI Manager)

| Capability | Current State | Needed For |
|------------|---------------|------------|
| Unified Docker mode CLI | `docker compose -f docker-compose.yml` only | Daily operations |
| Per-slot start/stop/restart | `docker compose restart warp1 vpn1` | Slot management |
| Port monitoring (1080–1091) | None | Verify SOCKS5 listeners |
| Container network status | `docker inspect` manually | Debug wg0/tun0 per slot |
| Traffic monitoring | None | Observe throughput per slot |
| Setup wizard (interactive) | `make-warp.sh` + `gen-compose.sh` (CLI only) | First-time setup |
| Health dashboard | Docker healthchecks (raw) | Unified status view |
| TUI for interactive use | None | User-friendly management |

## Decision: What to Build

**Recommended**: Hybrid CLI wrapper (`vpn-manager.sh`) with optional whiptail TUI.

**Reasoning**: 
- Project convention is bash scripts (`multi-vpn-proxy.sh`, `setup.sh`, etc.)
- Zero new dependencies if using whiptail/dialog (already on Debian/Ubuntu)
- Can start CLI-first, add TUI later
- Wraps existing `docker compose` + `gen-compose.sh` + `make-warp.sh`

**Files to create** (if/when implementation is authorized):
```
vpn-manager.sh              # CLI + optional TUI manager
audit/tui-research/         # This research (already created)
```

**Commands the CLI should support**:
```
vpn-manager setup           # Interactive setup wizard (wgcf + compose gen)
vpn-manager up              # docker compose up -d
vpn-manager down            # docker compose down
vpn-manager status          # docker compose ps + port check
vpn-manager logs <slot>     # docker compose logs warpN vpnN
vpn-manager restart <slot>  # docker compose restart warpN vpnN
vpn-manager ports           # Show 1080-1091 listeners via ss
vpn-manager tui             # Launch whiptail interactive menus
```
