#!/bin/bash
set -euo pipefail

AEGIS_BIN="/opt/aegis/bin"
AEGIS_MODELS="/opt/aegis/models"
BUILD_DIR="/tmp/stable-diffusion.cpp"
MODEL_URL="https://huggingface.co/stabilityai/sd-turbo/resolve/main/sd_turbo.safetensors"
MODEL_PATH="$AEGIS_MODELS/sd_turbo.safetensors"
SD_BIN="$AEGIS_BIN/sd"

if [[ $EUID -ne 0 ]]; then
  echo "[!] Run this script with sudo: sudo $0"
  exit 1
fi

echo "[*] Creating Aegis directories..."
mkdir -p "$AEGIS_BIN" "$AEGIS_MODELS"

echo "[*] Installing build dependencies..."
apt-get update -qq
apt-get install -y -qq build-essential cmake git wget

if [[ ! -x "$SD_BIN" ]]; then
  echo "[*] Cloning and compiling stable-diffusion.cpp..."
  rm -rf "$BUILD_DIR"
  git clone --recursive --depth 1 https://github.com/leejet/stable-diffusion.cpp "$BUILD_DIR"
  mkdir -p "$BUILD_DIR/build"
  cd "$BUILD_DIR/build"
  cmake .. -DSD_BUILD_EXAMPLES=ON
  make -j2

  if [[ -f "bin/sd-cli" ]]; then
    cp bin/sd-cli "$SD_BIN"
  else
    cp bin/sd "$SD_BIN"
  fi
  chmod +x "$SD_BIN"

  echo "[*] Cleaning up temporary build files..."
  cd /tmp
  rm -rf "$BUILD_DIR"
  echo "[+] Installed sd binary to $SD_BIN"
else
  echo "[*] $SD_BIN already exists, skipping build."
fi

if [[ ! -f "$MODEL_PATH" ]]; then
  echo "[*] Downloading sd_turbo.safetensors..."
  wget --progress=bar:force:noscroll -O "$MODEL_PATH" "$MODEL_URL"
  echo "[+] Downloaded model to $MODEL_PATH"
else
  echo "[*] $MODEL_PATH already exists, skipping download."
fi

echo "[*] Running quick smoke test..."
TEST_IMG="/tmp/aegis_sd_test.png"
if "$SD_BIN" -m "$MODEL_PATH" \
  -p "cyberpunk rooftop awning under a single lightbulb, neon city skyline in rain, cinematic" \
  -o "$TEST_IMG" --steps 4 --cfg-scale 1.0; then
  echo "[+] Smoke test succeeded: $TEST_IMG"
else
  echo "[!] Smoke test failed — check memory or binary output above."
  exit 1
fi

echo "[+] Done. You can now run: sudo aegis echo 3"