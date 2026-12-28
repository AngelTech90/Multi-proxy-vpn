## Specs

**S1**: Each VPN slot runs in its own network namespace with full isolation (no host network impact)

**S2**: WARP+Proton chain uses two containers per slot: warp (WireGuard) + vpn (OpenVPN) sharing the same netns

**S3**: No iptables/ip rules are applied on the host - all network changes are confined to container network namespaces

**S4**: Each slot gets a unique host port (127.0.0.1:1080..1091) mapped to container:1080

**S5**: Docker mode is the recommended architecture for new deployments (per Architecture Overview)

**S6**: Each slot has memory limits (warp: 16m, proton: 32m) and healthchecks that validate WireGuard handshake and proxy connectivity

**S7**: The system self-heals - if a container fails, Docker restarts it with the same configuration

**S8**: The security monitor validates connectivity through SOCKS5 proxies and detects IP leaks

**S9**: All credential handling is read-only and never logs usernames/passwords

**S9**: All credential handling is read-only and never logs usernames/passwords

## Tasks

T1: Create ODD documentation for Docker mode (S1-S9) - linked to S1-S9, route: audit/CHECKLIST.md, commit: commit with message "Add Docker mode specs to odd/tasks/warp-proton-docker.md" - note: "Create ODD documentation for Docker mode with feature specs and tasks"

T2: Create test files for gen-compose.sh, proton.sh, make-warp.sh - linked to S1-S9, route: testing/vpn-unit-test.sh, commit: commit with message "Add unit tests for Docker mode components" - note: "Create test files for critical Docker mode components"

T3: Complete audit checklist DM-1 to DM-6 - linked to S1-S9, route: audit/CHECKLIST.md, commit: commit with message "Complete Docker mode audit checklist" - note: "Mark Docker mode scenarios as passed in audit checklist"

T4: Document wgcf installation and usage - linked to S1-S9, route: audit/VERIFY.md, commit: commit with message "Add wgcf installation guide" - note: "Document how to install and use wgcf for WARP configuration"

T5: Verify Docker mode starts correctly - linked to S1-S9, route: docker/entrypoint.sh, commit: commit with message "Verify Docker mode starts correctly" - note: "Test that docker compose up -d starts all 12 slots correctly"