#!/usr/bin/env bash
set -euo pipefail

RUN_USER="${SUDO_USER:-$USER}"
VENV_DIR="/opt/aegis/venv-qwen3"
MODEL_DIR="/opt/aegis/models/qwen3-tts"
RENDER_SCRIPT="/opt/aegis/lib/echo/render_qwen3.py"

echo "[install] Installing system dependencies..."
sudo apt-get update
sudo apt-get install -y python3-venv ffmpeg libsndfile1

echo "[install] Creating directories owned by ${RUN_USER}..."
sudo mkdir -p "$VENV_DIR" "$MODEL_DIR" "$(dirname "$RENDER_SCRIPT")"
sudo chown -R "${RUN_USER}:${RUN_USER}" "$VENV_DIR" "$MODEL_DIR"

echo "[install] Building isolated Python venv..."
sudo -u "$RUN_USER" python3 -m venv "$VENV_DIR"

echo "[install] Installing CPU-only PyTorch and Qwen3-TTS..."
sudo -u "$RUN_USER" "$VENV_DIR/bin/pip" install --upgrade pip
sudo -u "$RUN_USER" "$VENV_DIR/bin/pip" install torch torchaudio --index-url https://download.pytorch.org/whl/cpu
sudo -u "$RUN_USER" "$VENV_DIR/bin/pip" install qwen-tts soundfile numpy huggingface_hub

echo "[install] Pre-downloading Qwen3-TTS 0.6B weights for offline use..."
sudo -u "$RUN_USER" "$VENV_DIR/bin/python" -c "
from huggingface_hub import snapshot_download
snapshot_download(
    'Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice',
    local_dir='${MODEL_DIR}'
)
"

echo "[install] Done. Verify /opt/aegis/lib/echo/render_qwen3.py is in place and executable."