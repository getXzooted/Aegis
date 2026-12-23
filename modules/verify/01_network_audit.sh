#!/bin/bash
# VERIFY 01: Pass/fail audit of firewall policies, outbound block, and sockets

PASS=0
FAIL=0

check_policy() {
    local chain="$1"
    if iptables -S "$chain" 2>/dev/null | grep -q "^-P $chain DROP$"; then
        log_success "[PASS] iptables $chain default policy is DROP"
        PASS=$((PASS + 1))
    else
        log_error "[FAIL] iptables $chain default policy is NOT DROP"
        FAIL=$((FAIL + 1))
    fi
}

check_policy INPUT
check_policy FORWARD
check_policy OUTPUT

if curl -sS --max-time 2 https://1.1.1.1 >/dev/null 2>&1; then
    log_error "[FAIL] Outbound HTTPS test succeeded (air-gap broken!)"
    FAIL=$((FAIL + 1))
else
    log_success "[PASS] Outbound HTTPS blocked (fail-closed)"
    PASS=$((PASS + 1))
fi

if ss -tlnp | grep -qE "llama-server|:${AEGIS_RUNTIME_BIND_PORT:-8080}"; then
    log_success "[PASS] llama-server listening on localhost port ${AEGIS_RUNTIME_BIND_PORT:-8080}"
    PASS=$((PASS + 1))
else
    log_warning "[WARN] llama-server not currently listening"
fi

log_info "Network scorecard: ${PASS} passed, ${FAIL} failed"
(( FAIL == 0 ))