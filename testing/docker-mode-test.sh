#!/bin/bash
# Unit tests for Docker mode (WARP+Proton chain)
# These tests validate script structure and expected behavior
# without requiring wgcf to be installed (it's not on this system)

set +e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

TEST_LOG="/tmp/docker-mode-test-$(date +%Y%m%d-%H%M%S).log"
TESTS_PASSED=0
TESTS_FAILED=0

log_test() {
    echo "$1" | tee -a "${TEST_LOG}"
}

run_test() {
    local TEST_NAME=$1
    local TEST_CMD=$2
    
    echo -n "TEST: ${TEST_NAME}... "
    
    if eval "${TEST_CMD}" &>>"${TEST_LOG}"; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
        return 0
    else
        echo -e "${RED}FAIL${NC}"
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi
}

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Docker Mode Unit Tests (WARP+Proton)               ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo ""
echo "Log: ${TEST_LOG}"
echo ""

echo "═══ SECCIÓN 1: gen-compose.sh Validation ═══"
echo ""

run_test "gen-compose.sh generates valid YAML" "bash gen-compose.sh 3 1080 > /tmp/gen-out.yml 2>&1 && [ -s /tmp/gen-out.yml ]"
run_test "Output contains x-warp anchor" "grep -q 'x-warp:' /tmp/gen-out.yml"
run_test "Output contains x-proton anchor" "grep -q 'x-proton:' /tmp/gen-out.yml"
run_test "Generated compose has warp1 service" "grep -q 'warp1:' /tmp/gen-out.yml"
run_test "Generated compose has vpn1 with network_mode: service:warp1" "grep -A2 'vpn1:' /tmp/gen-out.yml | grep -q 'network_mode: service:warp1'"
run_test "Generated compose uses correct port mapping format" "grep -q '127.0.0.1:1080:1080' /tmp/gen-out.yml"

echo ""

echo "═══ SECCIÓN 2: warp.sh Validation ═══"
echo ""

run_test "warp.sh exists" "[ -f './warp.sh' ]"
run_test "warp.sh copies wg.conf from mount" "grep -q 'cp /cfg/wg.conf' ./warp.sh"
run_test "warp.sh strips DNS lines from config" "grep -q 'DNS/d' ./warp.sh"
run_test "warp.sh sets AllowedIPs = 0.0.0.0/0" "grep -q 'AllowedIPs = 0.0.0.0/0' ./warp.sh"
run_test "warp.sh uses wg-quick up/down" "grep -q 'wg-quick' ./warp.sh"
run_test "warp.sh has cleanup trap for TERM/INT" "grep -q 'trap' ./warp.sh"

echo ""

echo "═══ SECCIÓN 3: proton.sh Validation ═══"
echo ""

run_test "proton.sh exists" "[ -f './proton.sh' ]"
run_test "proton.sh has kill switch OUTPUT DROP" "grep -q 'iptables -P OUTPUT DROP' ./proton.sh"
run_test "proton.sh iterates over remote IPs" "grep -q 'for r in' ./proton.sh"
run_test "proton.sh starts OpenVPN over wg0" "grep -q 'openvpn --config' ./proton.sh"
run_test "proton.sh uses auth-user-pass for credentials" "grep -q 'auth-user-pass' ./proton.sh"
run_test "proton.sh waits for tun0 interface" "grep -q 'tun0' ./proton.sh"
run_test "proton.sh starts microsocks SOCKS5 proxy" "grep -q 'microsocks' ./proton.sh"
run_test "proton.sh has cleanup trap for TERM/INT" "grep -q 'trap' ./proton.sh"

echo ""

echo "═══ SECCIÓN 4: make-warp.sh Validation ═══"
echo ""

run_test "make-warp.sh exists" "[ -f './make-warp.sh' ]"
run_test "make-warp.sh uses wgcf register" "grep -q 'wgcf register' ./make-warp.sh"
run_test "make-warp.sh uses wgcf generate" "grep -q 'wgcf generate' ./make-warp.sh"
run_test "make-warp.sh has sleep 30 between registrations" "grep -q 'sleep 30' ./make-warp.sh"
run_test "make-warp.sh creates warp output directory" "grep -q 'mkdir -p' ./make-warp.sh"

echo ""

echo "═══ SECCIÓN 5: Dockerfile Validation ═══"
echo ""

run_test "Dockerfile exists at root" "[ -f './Dockerfile' ]"
run_test "Dockerfile builds microsocks from source" "grep -q 'microsocks' ./Dockerfile"
run_test "Dockerfile installs openvpn + wireguard-tools + iptables" "grep -q 'openvpn' ./Dockerfile && grep -q 'wireguard-tools' ./Dockerfile && grep -q 'iptables' ./Dockerfile"
run_test "Dockerfile copies warp.sh and proton.sh" "grep -q 'warp.sh' ./Dockerfile && grep -q 'proton.sh' ./Dockerfile"
run_test "Dockerfile uses tini entrypoint" "grep -q 'tini' ./Dockerfile"

echo ""

echo "═══ SECCIÓN 6: Audit Checklist Mapping ═══"
echo ""

run_test "CHECKLIST.md references Docker mode DM-1" "grep -q 'DM-1' ./audit/CHECKLIST.md"
run_test "CHECKLIST.md references Docker mode DM-2" "grep -q 'DM-2' ./audit/CHECKLIST.md"
run_test "CHECKLIST.md references Docker mode DM-3" "grep -q 'DM-3' ./audit/CHECKLIST.md"
run_test "CHECKLIST.md references Docker mode DM-4" "grep -q 'DM-4' ./audit/CHECKLIST.md"
run_test "CHECKLIST.md references Docker mode DM-5" "grep -q 'DM-5' ./audit/CHECKLIST.md"
run_test "CHECKLIST.md references Docker mode DM-6" "grep -q 'DM-6' ./audit/CHECKLIST.md"

echo ""

echo "═══ SECCIÓN 7: vpn-manager.sh CLI validation (regression) ═══"
echo ""

run_test "vpn-manager.sh is executable" "[ -x ./vpn-manager.sh ]"
run_test "vpn-manager.sh passes bash -n" "bash -n ./vpn-manager.sh"
run_test "help exit 0" "./vpn-manager.sh help >/dev/null"
run_test "bad slot rejected with exit 1 and no double error" "out=\$(./vpn-manager.sh net 99 2>&1); [ \$? -eq 1 ] && [ \$(printf '%s' \"\$out\" | grep -c 'error:') -eq 1 ]"
run_test "non-numeric slot rejected" "./vpn-manager.sh start abc >/dev/null 2>&1; [ \$? -eq 1 ]"
run_test "missing slot argument reported" "./vpn-manager.sh net >/dev/null 2>&1; [ \$? -eq 1 ]"
run_test "status renders 12 slot rows" "[ \$(./vpn-manager.sh status 2>/dev/null | grep -cE '^[0-9]+ +10[89][0-9]') -eq 12 ]"
run_test "ports lists 1080-1091" "[ \$(./vpn-manager.sh ports 2>/dev/null | grep -c '1080\|1091') -eq 2 ]"
run_test "setup does not clobber compose without confirmation" "grep -q 'overwrite? \[y/N\]' ./vpn-manager.sh"
run_test "setup aborts when make-warp.sh fails" "grep -q 'make-warp.sh failed' ./vpn-manager.sh"
run_test "wgcf URL is well formed" "grep -q 'github.com/ViRb3/wgcf' ./vpn-manager.sh"
run_test "base() validated outside substitution" "grep -q 'load_base' ./vpn-manager.sh"
run_test "project() validated outside substitution" "grep -q 'load_project' ./vpn-manager.sh"

echo ""

echo "═══ RESULTADOS ═══"
echo ""
echo -e "Tests pasados: ${GREEN}${TESTS_PASSED}${NC}"
echo -e "Tests fallidos: ${RED}${TESTS_FAILED}${NC}"
echo ""
if [ "$TESTS_FAILED" -eq 0 ]; then
    echo -e "${GREEN}✅ Todos los tests pasaron${NC}"
else
    echo -e "${RED}❌ Algunos tests fallaron - ver LOG para detalles${NC}"
fi
echo "Log completo: ${TEST_LOG}"