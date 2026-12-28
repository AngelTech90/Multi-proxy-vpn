# TUI/CLI Research Subdirectory

This subdirectory contains research on building a TUI (terminal user interface) and CLI manager for the Multi-Proxy VPN System's Docker mode (WARP+Proton chain).

## Files

| File | Description |
|------|-------------|
| `TUI-RESEARCH.md` | Full research: TUI libraries for bash, Docker monitoring tools, gap analysis, recommended architecture |
| `TUI-GAP-ANALYSIS.md` | Comparison of current project state vs. needed TUI/CLI capabilities |
| `README.md` | This file |

## Summary

The project currently has no unified CLI or TUI for Docker mode operations. All container management is done via raw `docker compose` commands. Research identified:

- **TUI libraries**: `boxlib`, `terminal-menus.sh`, `gum`, `whiptail`, `dialog` — all usable from bash
- **Docker TUI tools**: `lazycompose`, `dry`, `kontop`, `container-stats`, `dpad` — reference models
- **Port monitoring tools**: `portview`, `portradar`, `portop`, `prt`, `lirts` — reference for 1080–1091 monitoring
- **Recommended approach**: Hybrid CLI wrapper (`vpn-manager.sh`) with optional whiptail TUI, matching project's bash-script convention

## Status

**Research only** — no implementation has been created. This is evidence for a future decision on whether to add TUI/CLI management to the project.
