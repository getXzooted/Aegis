mkdir -p lib/echo config
cat <<'EOF' > lib/echo/install_tts.sh
#!/usr/bin/env bash
set -euo pipefail

PIPER_DIR="/opt/aegis/bin/piper"
MODEL_DIR="/opt/aegis/models"
VOICE_NAME="en_GB-vctk-medium"
SPEAKER_NAME="p239"
LENGTH_SCALE="1.8"
SENTENCE_SILENCE="0.25"

mkdir -p "$PIPER_DIR" "$MODEL_DIR"

echo "[*] Downloading Piper TTS (ARM64)..."
curl -sSL "https://github.com/rhasspy/piper/releases/download/2023.11.14-2/piper_linux_aarch64.tar.gz" \
  | tar -xz -C /opt/aegis/bin/

echo "[*] Downloading voice model (v1.0.0): ${VOICE_NAME}..."
curl -fL "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/en/en_GB/vctk/medium/${VOICE_NAME}.onnx?download=true" \
  -o "${MODEL_DIR}/${VOICE_NAME}.onnx"
curl -fL "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/en/en_GB/vctk/medium/${VOICE_NAME}.onnx.json?download=true" \
  -o "${MODEL_DIR}/${VOICE_NAME}.onnx.json"

SPEAKER_ID=$(grep -o "\"${SPEAKER_NAME}\": *[0-9]*" "${MODEL_DIR}/${VOICE_NAME}.onnx.json" | grep -o '[0-9]*$' || echo "13")

echo "[*] Running smoke test (${SPEAKER_NAME}, ID ${SPEAKER_ID})..."
echo "& Hello Operator. Echo is online and ready to tell a story." \
  | "${PIPER_DIR}/piper" \
    --model "${MODEL_DIR}/${VOICE_NAME}.onnx" \
    --speaker "$SPEAKER_ID" \
    --length_scale "$LENGTH_SCALE" \
    --sentence_silence "$SENTENCE_SILENCE" \
    --output_file /tmp/echo_test.wav

echo "[+] Piper installed! Test audio saved to /tmp/echo_test.wav"
EOF
chmod +x lib/echo/install_tts.sh