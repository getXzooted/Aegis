#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "[ERR] Run with: sudo bash $0"; exit 1; }

AEGIS_DIR="/opt/aegis"
MODELS_DIR="$AEGIS_DIR/models"
LLM_MODEL="$MODELS_DIR/OLMo-2-1124-7B-Instruct-Q4_K_M.gguf"
QWEN_BASE_DIR="$MODELS_DIR/qwen3-tts-base"
REF_WAV="$QWEN_BASE_DIR/ref_echo.wav"
REPO_URL="${AEGIS_REPO:-https://github.com/getxzooted/aegis.git}"
TMP_DIR="$(mktemp -d /tmp/aegis-update.XXXXXX)"
HARDENED=0

# Always clean up temp clone and re-harden on exit if not already hardened
cleanup_and_harden() {
    rm -rf "$TMP_DIR"
    if [[ "$HARDENED" -eq 0 ]]; then
        echo "[*] Re-applying offline lockdown..."
        aegis harden || echo "[WARN] aegis harden returned non-zero; inspect iptables!"
    fi
}
trap cleanup_and_harden EXIT

echo "[*] Opening minimal outbound egress (DNS + HTTPS only; INPUT stays DROP)..."
iptables -I INPUT 1 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -I OUTPUT 1 -p udp --dport 53 -j ACCEPT
iptables -I OUTPUT 1 -p tcp --dport 53 -j ACCEPT
iptables -I OUTPUT 1 -p tcp --dport 443 -j ACCEPT

echo "[*] Cloning latest Aegis repo into $TMP_DIR..."
git clone --depth 1 "$REPO_URL" "$TMP_DIR"

echo "[*] Syncing code files to $AEGIS_DIR (models/ and venvs untouched)..."
for item in bin config core lib modules env.sh; do
    if [[ -e "$TMP_DIR/$item" ]]; then
        rm -rf "$AEGIS_DIR/$item"
        cp -r "$TMP_DIR/$item" "$AEGIS_DIR/"
    fi
done

chmod +x "$AEGIS_DIR/bin/aegis"
find "$AEGIS_DIR" -type f -name "*.sh" -exec chmod +x {} +
ln -sf "$AEGIS_DIR/bin/aegis" /usr/local/bin/aegis

echo "[*] Verifying preserved models..."
if [[ -f "$LLM_MODEL" ]]; then
    chown root:aegis "$LLM_MODEL"
    chmod 0440 "$LLM_MODEL"
    echo "[+] LLM model preserved: $LLM_MODEL"
else
    echo "[WARN] Expected LLM model not found at $LLM_MODEL"
fi

if [[ -d "$QWEN_BASE_DIR" && -f "$REF_WAV" ]]; then
    echo "[+] Qwen3-TTS Base model & ref_echo.wav preserved."
elif [[ -d "$QWEN_BASE_DIR" ]]; then
    echo "[WARN] Qwen3-TTS Base found, but $REF_WAV is missing."
else
    echo "[WARN] Qwen3-TTS Base not found at $QWEN_BASE_DIR — run lib/echo/install_qwen3_tts_base.sh if needed."
fi

echo "[*] Restarting aegis-llm.service..."
systemctl restart aegis-llm.service

echo "[*] Waiting for health check..."
for i in $(seq 1 30); do
    if curl -sf http://127.0.0.1:8080/health >/dev/null 2>&1; then
        echo "[+] Server is healthy."
        break
    fi
    sleep 2
done

echo "[*] Running timed inference smoke test (60s timeout)..."
TEST_REPLY=$(timeout 60 bash -c 'aegis query "Reply with the single word: OK"' 2>/dev/null || true)
if [[ -z "${TEST_REPLY//[[:space:]]/}" ]]; then
    echo "[ERR] Smoke test failed or timed out."
    exit 1
fi
echo "[+] Smoke test passed: $TEST_REPLY"

echo "[*] Re-applying offline lockdown..."
aegis harden
HARDENED=1

echo "[*] Verifying locked-down node..."
aegis verify

echo "[+] Aegis update complete and locked down!"