#!/bin/bash
# FILESYSTEM 01: Enforce read-only permissions on models and strict config ownership

[[ "${AEGIS_HARDENING_LOCK_MODEL_PERMS:-true}" == "true" ]] || return 0

chown -R root:root "$AEGIS_ROOT"
chmod -R go-w "$AEGIS_ROOT"
chmod 0640 "$CONFIG_DIR"/*.yml

chown -R root:"$AEGIS_SYSTEM_USER" "$AEGIS_SYSTEM_MODELS_DIR" "$AEGIS_SYSTEM_RUNTIME_DIR"
chmod 0750 "$AEGIS_SYSTEM_MODELS_DIR"
find "$AEGIS_SYSTEM_MODELS_DIR" -type f \
    \( -name "*.gguf" -o -name "*.safetensors" -o -name "*.onnx" -o -name "*.pt" -o -name "*.pth" -o -name "*.bin" \) \
    -exec chmod 0440 {} +

log_success "Models locked read-only (0440) and $AEGIS_ROOT write-protected."