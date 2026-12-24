#!/bin/bash
# INSTALL: Phase 0 Bootstrap (Installs yq + core build/firewall deps)
set -euo pipefail

INSTALL_DIR="${AEGIS_ROOT:-/opt/aegis}"
if [[ -f "$INSTALL_DIR/core/logger.sh" ]]; then
    source "$INSTALL_DIR/core/logger.sh"
else
    log_info()    { echo "[INFO] $*"; }
    log_success() { echo "[ OK ] $*"; }
    log_error()   { echo "[ERR ] $*" >&2; }
fi

if [[ $EUID -ne 0 ]]; then
    log_error "bootstrap.sh must be run as root."
    exit 1
fi

YQ_BIN="/usr/local/bin/yq"
if [[ ! -x "$YQ_BIN" ]]; then
    case "$(uname -m)" in
        aarch64|arm64) YQ_ARCH="arm64" ;;
        x86_64)        YQ_ARCH="amd64" ;;
        *)
            log_error "Unsupported architecture for yq: $(uname -m)"
            exit 1
            ;;
    esac
    log_info "Installing yq (${YQ_ARCH})..."
    curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${YQ_ARCH}" -o "$YQ_BIN"
    chmod +x "$YQ_BIN"
    log_success "Installed yq -> $YQ_BIN"
else
    log_info "yq already installed at $YQ_BIN."
fi

log_info "Installing base build and security packages..."
DEBIAN_FRONTEND=noninteractive apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    build-essential cmake git curl jq iptables iptables-persistent zram-tools

log_success "Phase 0 bootstrap complete."