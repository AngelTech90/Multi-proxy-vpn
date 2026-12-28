# TUI & CLI Management Research — Multi-Proxy VPN System

## Objective

Compare existing web resources and tools for building a TUI (terminal user interface) and CLI manager for:
- Setup of the WARP+Proton chain (docker compose up/down)
- Connection management (start/stop/restart individual slots)
- Port monitoring (1080–1091 SOCKS5 listeners)
- Network monitoring (container netns, wg0, tun0)
- Traffic monitoring (throughput per slot)
- Basic usage workflow

This research is **not** an implementation requirement — it is evidence gathering for deciding whether to add a TUI/CLI manager to the project.

## Current Project State (What We Have)

### Existing CLI tooling
| File | Purpose | Coverage |
|------|---------|----------|
| `multi-vpn-proxy.sh` | Main orchestrator (bash mode: start/stop/status/test/spec/docker) | Bash mode only; Docker mode subcommands exist but point to legacy `docker/entrypoint.sh` pattern |
| `setup.sh` | Installer (deps, dirs, credentials, users, script deployment) | Bash mode |
| `vpn-monitor-control.sh` | CLI wrapper for security monitor daemon | Bash mode connectivity + IP leak checks |
| `vpn-debug.sh` | Manual inspection: logs/status/network/test/all | Bash mode |
| `gen-compose.sh` | Generates `docker-compose.yml` from N slots + base port | Docker mode (WARP+Proton) |
| `make-warp.sh` | Generates `warp/wgX.conf` via `wgcf register`+`generate` | Docker mode setup |
| `docker compose -f docker-compose.yml` | Standard Docker Compose CLI | Docker mode (no wrapper) |

### Gaps (no existing tool covers)
- No unified CLI for Docker mode WARP+Proton (no `multi-vpn-proxy.sh docker …` subcommands implemented)
- No TUI for slot management (start/stop/restart per slot)
- No port monitor for 1080–1091 listeners
- No traffic/throughput monitor per slot
- No container network namespace viewer (wg0/tun0 status)

---

## Research Findings: TUI Libraries for Bash

### boxlib (iusmac/boxlib)
- **URL**: https://github.com/iusmac/boxlib
- **Type**: Pure Bash library for TUI applications
- **Backends**: Whiptail and Dialog
- **Use case**: Installers, rescue disks, interactive scripts
- **Pros**: MIT licensed, pure Bash, portable, supports both whiptail and dialog
- **Cons**: Last activity 2024-12, may be small community
- **Relevance**: Could build setup wizard and interactive menus for WARP+Proton slots

### terminal-menus.sh (sc0ttj)
- **URL**: https://github.com/sc0ttj/terminal-menus.sh
- **Type**: Bash TUI library, Bash 3.2+ and BusyBox Ash compatible
- **Backends**: whiptail and dialog widgets + TrueColor/modern layouts
- **Pros**: Dependency-light, modern widgets, BusyBox-compatible (useful inside Alpine containers)
- **Cons**: Newer project, smaller ecosystem
- **Relevance**: Good candidate for slot management menus inside containers or on host

### script-dialog (lunarcloud)
- **URL**: https://github.com/lunarcloud/script-dialog
- **Type**: Auto-selects best available dialog system (kdialog, zenity, whiptail, dialog)
- **Pros**: Cross-desktop, picks best available UI backend
- **Cons**: More GUI-oriented than pure terminal
- **Relevance**: Less relevant for pure TUI; could be useful for desktop Linux setup

### gum (charmbracelet/gum)
- **Mentioned in**: https://www.mironsoft.de/en/blog/bash-gum-whiptail-tui-menus-in-bash-scripts
- **Type**: Modern TUI tool for shell scripts (Go binary)
- **Pros**: Professional-looking TUI, well-maintained
- **Cons**: Requires installing a Go binary (not pure Bash)
- **Relevance**: Good if we accept adding a dependency

### whiptail / dialog (system packages)
- **whiptail**: Default on Debian/Ubuntu installer tooling
- **dialog**: More feature-rich, common on RHEL-family
- **Widgets**: menus, message boxes, input boxes, checklists, gauges
- **Pattern**: Output via stderr; capture with `2>&1 >/dev/tty` or `$()` command substitution
- **Relevance**: Zero-dependency baseline — already available on most Linux systems

---

## Research Findings: Docker/Container TUI & Monitoring Tools

### lazycompose (mcbulazs / Lifailon)
- **URL**: https://github.com/mcbulazs/lazycompose
- **Type**: Terminal UI for managing Docker Compose stacks
- **Features**: Scans folders for compose files, start/stop/restart/pull/edit/tail logs, live logs, command palette, search
- **Pros**: Compose-focused, live status from docker events
- **Cons**: Separate binary, not specific to our WARP+Proton architecture
- **Relevance**: Reference model for how a Compose-manager TUI should work

### dry (moncho/dry)
- **URL**: https://github.com/moncho/dry
- **Type**: Terminal app for Docker and Docker Compose
- **Features**: Browse containers/images/networks/volumes, manage Compose projects, drift detection
- **Pros**: Full Docker CLI equivalent in TUI
- **Cons**: Go binary dependency
- **Relevance**: Good reference for container/network browsing

### kontop (peppepace/kontop)
- **URL**: https://github.com/peppepace/kontop
- **Type**: htop-style container monitor, single bash script
- **Features**: Docker + Podman, containers grouped by compose project, no extra packages
- **Pros**: Pure bash script (fits our stack), interactive
- **Cons**: Monitor only, no setup wizard
- **Relevance**: Best model for a bash-based container monitor

### container-stats (Anuar-boop)
- **URL**: https://github.com/Anuar-boop/container-stats
- **Type**: Pure Bash Docker container statistics dashboard
- **Features**: CPU, memory, network I/O, block I/O, health checks, restart counts, image sizes, port mappings
- **Pros**: Pure bash, real-time stats, health checks
- **Cons**: Monitor only
- **Relevance**: Reference for per-slot resource monitoring

### portview / portradar / portop / prt / lirts / PortPulse / sonars
- **Type**: Port/process TUI viewers
- **Features**: Show listening ports, owning processes, Docker container mapping, kill/stop actions, auto-refresh
- **Relevance**: Reference for monitoring 1080–1091 SOCKS5 ports and mapping them to warp/vpn containers

### dpad (spar/tap/dpad)
- **URL**: https://dpad.sh/
- **Type**: Terminal UI + CLI for Docker/Podman
- **Features**: Live stats with sparklines, logs, Compose project controls
- **Relevance**: Good model for combined CLI+TUI approach

---

## Gap Analysis: What's Missing vs. What Exists

| Feature | Existing in Project | External Tool Model | Gap |
|---------|-------------------|---------------------|-----|
| Setup wizard (wgcf + compose gen) | `make-warp.sh`, `gen-compose.sh` (CLI, no TUI) | boxlib, terminal-menus.sh, gum | No interactive setup wizard |
| Slot start/stop/restart | `docker compose` only | lazycompose, dry, kontop | No per-slot CLI wrapper |
| Port monitoring (1080–1091) | None | portview, portradar, portop, prt | No port listener viewer |
| Container monitoring | `docker compose ps` | kontop, container-stats, dry | No per-slot resource dashboard |
| Traffic monitoring | None | None specific | No per-slot throughput |
| Network namespace view | None | dry (networks browsing) | No wg0/tun0 status per slot |
| Health check dashboard | Docker healthchecks | container-stats, lazycompose | No unified health view |

---

## Recommended Architecture for a TUI/CLI Manager

### Option A: Pure Bash + whiptail/dialog (Zero new dependencies)
- **Setup wizard**: `whiptail --menu` for mode selection (bash/docker), slot count, base port
- **Slot management**: `dialog --menu` list of warp1..warp12/vpn1..vpn12 with start/stop/restart
- **Port monitor**: `whiptail --gauge` + `ss -tlnp` parsing for 1080–1091
- **Container status**: Parse `docker compose ps` output
- **Pros**: Zero new dependencies, works on any Linux
- **Cons**: Limited visual richness, whiptail output via stderr quirks

### Option B: bash + gum (Modern TUI, one Go binary dependency)
- **Setup wizard**: `gum choose`, `gum input`, `gum confirm`
- **Slot management**: `gum table` or `gum choose` with status indicators
- **Monitoring**: `gum spin` for loading, `gum style` for output
- **Pros**: Professional look, easy to write
- **Cons**: Requires installing `gum` binary

### Option C: Hybrid CLI wrapper around docker compose
- **CLI**: `vpn-manager up`, `vpn-manager down`, `vpn-manager status`, `vpn-manager logs <slot>`, `vpn-manager ports`
- **TUI mode**: `vpn-manager tui` launches whiptail/dialog menus
- **Pros**: Gradual adoption, CLI first then TUI optional
- **Cons**: More code to maintain

### Recommended: Option C (Hybrid CLI + Optional TUI)
Start with a bash CLI wrapper (`vpn-manager.sh`) that:
1. Wraps `docker compose` for the WARP+Proton compose file
2. Provides per-slot operations (start/stop/restart/status/logs)
3. Provides port monitoring (`ss -tlnp | grep 108[0-9]`)
4. Optionally launches a whiptail TUI for interactive use

This matches the project's existing bash-script convention (`multi-vpn-proxy.sh`, `setup.sh`, etc.).

---

## How This Fits the Existing Project

### Integration points
- **`multi-vpn-proxy.sh`**: Add `docker` subcommands or create separate `vpn-manager.sh` for Docker mode
- **`gen-compose.sh`**: Already generates the compose file; TUI would call it
- **`make-warp.sh`**: Setup wizard would call this for WARP config generation
- **`docker-compose.yml`**: The target of all container operations
- **`proton.sh` / `warp.sh`**: Container entrypoints; TUI would monitor their health via Docker healthchecks
- **`vpn-security-monitor.sh`**: Existing daemon for connectivity/IP leak checks; TUI could display its output

### File locations for new TUI/CLI
```
docker/                 # Existing Docker mode directory
├── vpn-manager.sh      # NEW: CLI + optional TUI manager
├── Dockerfile
├── docker-compose.yml
├── entrypoint.sh
├── warp.sh
└── proton.sh
```

Or at project root:
```
vpn-manager.sh          # NEW: top-level CLI manager
```

---

## Sources Consulted

### TUI Libraries
1. iusmac/boxlib — https://github.com/iusmac/boxlib
2. sc0ttj/terminal-menus.sh — https://github.com/sc0ttj/terminal-menus.sh
3. lunarcloud/script-dialog — https://github.com/lunarcloud/script-dialog
4. devopsaitoolkit blog (dialog/whiptail) — https://devopsaitoolkit.com/blog/building-bash-tui-menus-with-dialog-and-whiptail/
5. whiptail Debian manpage — https://manpages.debian.org/trixie/whiptail/whiptail.1.en.html
6. Ubuntu dialog manpage — https://manpages.ubuntu.com/manpages/noble/man1/dialog.1.html

### Docker/Container TUI & Monitoring
7. mcbulazs/lazycompose — https://github.com/mcbulazs/lazycompose
8. moncho/dry — https://github.com/moncho/dry
9. peppepace/kontop — https://github.com/peppepace/kontop
10. Anuar-boop/container-stats — https://github.com/Anuar-boop/container-stats
11. spar/tap/dpad — https://dpad.sh/
12. dialmaster/DockTUI — https://github.com/dialmaster/DockTUI
13. strmax195-hue/docktui — https://github.com/strmax195-hue/docktui
14. mattbradbury/portview — https://github.com/mattbradbury/portview
15. gbose01/portradar — https://github.com/gbose01/portradar
16. padovanl/portop — https://padovanl.github.io/portop/
17. rekurt/prt — https://github.com/rekurt/prt
18. EvilUnicornLabs/lirts — https://github.com/EvilUnicornLabs/lirts
19. the-shadow-0/PortPulse — https://github.com/the-shadow-0/PortPulse
20. fcoury/sonars — https://github.com/fcoury/sonars
