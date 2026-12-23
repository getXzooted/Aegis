#!/bin/bash
# FILESYSTEM 01: Enforce read-only permissions on models and strict config ownership

[[ "${AEGIS_HARDENING_LOCK_MODEL_PERMS:-true}" == "true" ]] || return 0

AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
MODELS_DIR="${AEGIS_SYSTEM_MODELS_DIR:-/opt/aegis/models}"

chown -R root:root "$AEGIS_ROOT"
chmod -R go-w "$AEGIS_ROOT"
chmod 0640 "$CONFIG_DIR"/*.yml

chown -R root:"$AI_USER" "$MODELS_DIR" "${AEGIS_SYSTEM_RUNTIME_DIR:-/opt/aegis/runtime}"
chmod 0750 "$MODELS_DIR"
find "$MODELS_DIR" -type f \( -name "*.gguf" -o -name "*.safetensors" -o -name "*.onnx" -o -name "*.pt" -o -name "*.pth" -o -name "*.bin" \) -exec chmod 0440 {} +
log_success "Models locked read-only (0440) and /opt/aegis write-protected."