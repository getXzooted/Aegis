#!/bin/bash
# INSTALL: Phase 0 Bootstrap (Installs arm64 yq + core build/firewall deps)
set -euo pipefail

YQ_BIN="/usr/local/bin/yq"
if [[ ! -x "$YQ_BIN" ]]; then
    echo "[*] Installing yq (arm64)..."
    curl -sSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_arm64" -o "$YQ_BIN"
    chmod +x "$YQ_BIN"
fi

echo "[*] Installing base build and security packages..."
DEBIAN_FRONTEND=noninteractive apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    build-essential cmake git curl iptables iptables-persistent zram-tools
