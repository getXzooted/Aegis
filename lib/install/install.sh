#!/bin/bash
# AEGIS TRUE INSTALL SCRIPT (Single-Pass: Bootstrap -> Prep -> Scan -> Build -> Smoke Test -> Harden -> Verify)
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "[ERR ] Run with: sudo bash $0" >&2; exit 1; }

WAS_LOCKED=0
iptables -S OUTPUT 2>/dev/null | grep -q "^-P OUTPUT DROP$" && WAS_LOCKED=1
HARDENED=0
STAGED_MODEL="${1:-$PWD/$AEGIS_RUNTIME_MODEL_FILE}"
REPO_RAW="${AEGIS_REPO_RAW:-https://raw.githubusercontent.com/getXzooted/aegis/main/install.sh}"

cleanup_and_harden() {
    local rc=$?
    if [[ "$rc" -ne 0 && "$HARDENED" -eq 0 && "$WAS_LOCKED" -eq 1 ]] && command -v aegis >/dev/null 2>&1; then
        echo "[WARN] Setup exited early (code $rc). Re-applying offline lockdown..." >&2
        aegis harden || echo "[ERR ] Failed to re-apply 'aegis harden'; check iptables!" >&2
    fi
}
trap cleanup_and_harden EXIT

# 1. Ensure outbound access for bootstrap & llama.cpp build
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT
iptables -P FORWARD ACCEPT
iptables -F

# 2. Bootstrap Aegis runtime files into /opt/aegis
echo "[*] Bootstrapping Aegis..."
curl -sSL "$REPO_RAW" | bash

# Load centralized config (env.sh + config/aegis.yml)
# source /opt/aegis/env.sh

# 3. Verify staged model exists before doing heavy compilation
if [[ ! -f "$STAGED_MODEL" ]]; then
    log_error "Missing staged model: $STAGED_MODEL"
    exit 1
fi

# 4. Run OS prep (unprivileged user, ZRAM, THP)
log_step "Running OS prep..."
aegis install

# 5. Scan, verify, promote (0440), and pin model SHA-256 into manifest
log_step "Scanning & pinning model: $AEGIS_RUNTIME_MODEL_FILE"
aegis scan "$STAGED_MODEL" --pin

# 6. Compile llama.cpp offline (-DLLAMA_CURL=OFF) and deploy hardened systemd unit
log_step "Compiling llama.cpp and deploying service..."
aegis runtime

# 7. Wait for health endpoint
HEALTH_URL="http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/health"
log_info "Waiting for $HEALTH_URL..."
healthy=0
for i in $(seq 1 45); do
    if curl -sf "$HEALTH_URL" >/dev/null 2>&1; then
        healthy=1
        log_success "Server is healthy."
        break
    fi
    sleep 2
done

if [[ "$healthy" -ne 1 ]]; then
    log_error "Health check timed out. Skipping 'aegis harden' so network stays up."
    exit 1
fi

# 8. Timed inference smoke test (minimal 8-token greedy check)
log_info "Running inference smoke test (180s timeout)..."
test_reply="$(curl -sf --max-time 180 -X POST "http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/completion" \
    -H "Content-Type: application/json" \
    -d '{"prompt":"Reply with the single word: OK","n_predict":8,"temperature":0}' \
    | jq -r '.content // empty' 2>/dev/null || true)"

if [[ -z "${test_reply//[[:space:]]/}" ]]; then
    log_error "Smoke test failed or timed out. Skipping 'aegis harden' so network stays up."
    exit 1
fi

log_success "Smoke test passed: $test_reply"

# 9. Apply fail-closed offline lockdown & verify
log_step "Applying offline lockdown..."
aegis harden
HARDENED=1

log_step "Verifying locked-down node..."
aegis verify

log_success "Aegis install complete and locked down!"