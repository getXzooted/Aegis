#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "[ERR] Run with: sudo bash $0"; exit 1; }

RUN_USER="${SUDO_USER:-echo}"
MODELS_DIR="/opt/aegis/models"
BASE_DIR="$MODELS_DIR/qwen3-tts-base"
QWEN_VENV="/opt/aegis/venv-qwen3"

if [[ ! -x "$QWEN_VENV/bin/python" ]]; then
    python3 -m venv "$QWEN_VENV"
    "$QWEN_VENV/bin/pip" install --upgrade pip
    "$QWEN_VENV/bin/pip" install torch soundfile huggingface_hub qwen-tts
fi

mkdir -p "$BASE_DIR"
"$QWEN_VENV/bin/python" -c "
from huggingface_hub import snapshot_download
snapshot_download('Qwen/Qwen3-TTS-12Hz-0.6B-Base', local_dir='$BASE_DIR', ignore_patterns=['*.md'])
"

if id "$RUN_USER" &>/dev/null && getent group aegis &>/dev/null; then
    usermod -aG aegis "$RUN_USER" 2>/dev/null || true
fi
chown -R root:aegis "$MODELS_DIR"
chmod 0750 "$MODELS_DIR"
chmod -R g+rX "$BASE_DIR" "$QWEN_VENV"

echo "[+] Installed Qwen3-TTS-12Hz-0.6B-Base -> $BASE_DIR"