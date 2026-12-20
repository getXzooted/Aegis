mkdir -p lib/echo config
cat <<'EOF' > lib/echo/install_tts.sh
#!/usr/bin/env bash
set -euo pipefail

PIPER_DIR="/opt/aegis/bin/piper"
MODEL_DIR="/opt/aegis/models"
VOICE_NAME="en_US-lessac-medium"

mkdir -p "$PIPER_DIR" "$MODEL_DIR"

echo "[*] Downloading Piper TTS (ARM64)..."
curl -sSL "https://github.com/rhasspy/piper/releases/download/2023.11.14-2/piper_linux_aarch64.tar.gz" \
  | tar -xz -C /opt/aegis/bin/

echo "[*] Downloading voice model: ${VOICE_NAME}..."
curl -sSL "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/lessac/medium/${VOICE_NAME}.onnx?download=true" \
  -o "${MODEL_DIR}/${VOICE_NAME}.onnx"
curl -sSL "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/lessac/medium/${VOICE_NAME}.onnx.json?download=true" \
  -o "${MODEL_DIR}/${VOICE_NAME}.onnx.json"

echo "[*] Running smoke test..."
echo "Hello Operator. Echo is online and ready to tell a story." \
  | "${PIPER_DIR}/piper" --model "${MODEL_DIR}/${VOICE_NAME}.onnx" --output_file /tmp/echo_test.wav

echo "[+] Piper installed! Test audio saved to /tmp/echo_test.wav"
EOF
chmod +x lib/echo/install_tts.sh