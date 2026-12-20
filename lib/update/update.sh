#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "[ERR] Run with: sudo bash $0"; exit 1; }

MODEL="OLMo-2-1124-7B-Instruct-Q4_K_M.gguf"
MODEL_PATH="/opt/aegis/models/$MODEL"
PIPER_MODEL="/opt/aegis/models/en_GB-vctk-medium.onnx"
PIPER_JSON="/opt/aegis/models/en_GB-vctk-medium.onnx.json"

echo "[*] Temporarily opening firewall for Git/HTTP updates..."
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT
iptables -P FORWARD ACCEPT
iptables -F

echo "[*] Pulling latest Aegis code from getxzooted/aegis..."
curl -sSL "https://raw.githubusercontent.com/getxzooted/aegis/main/install.sh" | bash

echo "[*] Ensuring model files are untouched and permissions are intact..."
if [[ -f "$MODEL_PATH" ]]; then
    chown root:aegis "$MODEL_PATH"
    chmod 0440 "$MODEL_PATH"
    echo "[+] LLM model preserved: $MODEL_PATH"
else
    echo "[WARN] Expected LLM model not found at $MODEL_PATH"
fi

if [[ -f "$PIPER_MODEL" && -f "$PIPER_JSON" ]]; then
    echo "[+] Piper VCTK voice model preserved: $PIPER_MODEL"
else
    echo "[WARN] Piper VCTK model not found in /opt/aegis/models/ — run lib/echo/install_tts.sh if needed."
fi

echo "[*] Restarting Aegis service (skipping llama.cpp recompile)..."
systemctl restart aegis 2>/dev/null || true

echo "[*] Checking health..."
sleep 3
curl -s http://127.0.0.1:8080/health && echo ""

echo "[*] Running timed inference smoke test (60s timeout)..."
TEST_REPLY=$(timeout 60 bash -c 'aegis query "Reply with the single word: OK"' 2>/dev/null || true)

if [[ -z "${TEST_REPLY//[[:space:]]/}" ]]; then
    echo "[ERR] Smoke test failed or timed out. Skipping 'aegis harden' so network stays up."
    exit 1
fi
echo "[+] Smoke test passed: $TEST_REPLY"

echo "[*] Re-applying offline lockdown..."
aegis harden

echo "[*] Verifying locked-down node..."
aegis verify

echo "[+] Aegis update complete and locked down!"