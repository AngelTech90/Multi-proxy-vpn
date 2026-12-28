# Audit Log — Findings Tracker

> One row per finding. Use `ID` from the checklist (NI-*, CH-*, VL-*, etc.) plus a sequential counter. Update `Status` as work progresses.

---

## Findings

| ID | Checklist Ref | Severity | File | Line | Issue | Recommendation | Status | Owner | Date |
|----|---------------|----------|------|------|-------|----------------|--------|-------|------|
| A-001 | NI-1 | CRITICAL | multi-vpn-proxy.sh | 488 | `iptables -t mangle -F OUTPUT` wipes host chain | Removed; verify no other `-F` | ✅ Fixed | | |
| A-002 | NI-2 | CRITICAL | setup.sh | ~174 | Same flush in cleanup | Surgical `-D` per UID | ✅ Fixed | | |
| A-003 | NI-3 | CRITICAL | setup_vpn_proxy | ~200 | OpenVPN DNS hijack | `route-nopull` + `pull-filter` | ✅ Fixed | | |
| A-004 | NI-5 | CRITICAL | configure_routing_v3 | 301 | Routes leak into main table | `route-nopull` eliminates pushes | ✅ Fixed | | |
| A-005 | CL-3 | HIGH | setup.sh | ~100 | `set -e` + apt failure aborts | `|| log_warn` | ✅ Fixed | | |
| A-006 | CL-2 | HIGH | setup.sh | 161 | Cleanup loop 100–105 only | `seq 100 111` + correct UID | ✅ Fixed | | |
| A-007 | VL-2 | HIGH | setup_vpn_proxy | ~233 | Duplicate `dev` block | Collapsed to single block | ✅ Fixed | | |
| A-008 | VL-6 | HIGH | multi-vpn-proxy.sh | 88 | Fixed `sleep 5` gateway detection | Polling loop + validation | 🔍 Verify | | |
| A-009 | SM-1 | HIGH | vpn-security-monitor.sh | 13 | Wrong `VPN_DIR` | `/usr/local/bin/ovpn` | 🔍 Verify | | |
| A-010 | DT-1 | LOW | vpn-debug.sh | 118 | Outdated VPN list (`norway`) | Correct 12 VPNs | 🔍 Verify | | |

---

## Status Legend

| Status | Meaning |
|--------|---------|
| 🔍 Verify | Need to confirm fix is present in code |
| ❌ Open | Confirmed missing/broken |
| 🚧 In Progress | Fix underway |
| ✅ Fixed | Fix verified in code |
| ⚠️ Accepted | Risk accepted with justification |
| ➖ Not Applicable | Out of scope |

---

## Verification Notes

- A-008: Check `get_vpn_gateway()` — fixed sleep vs polling loop.
- A-009: Check `VPN_DIR` assignment in `vpn-security-monitor.sh`.
- A-010: Check `vpn-debug.sh` test command.

---

## Sign-off

| Role | Name | Date | Decision |
|------|------|------|----------|
| Auditor | | | |
| Reviewer | | | |
| Approver | | | |

**Final recommendation:** GO / GO_WITH_FIXES / NO-GO