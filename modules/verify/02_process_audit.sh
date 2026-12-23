#!/bin/bash
# VERIFY 02: Confirm unprivileged execution and read-only model permissions

AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
MODELS_DIR="${AEGIS_SYSTEM_MODELS_DIR:-/opt/aegis/models}"

if pgrep -u "$AI_USER" -x llama-server >/dev/null 2>&1; then
    log_success "[PASS] llama-server running under unprivileged user: $AI_USER"
else
    log_warning "[WARN] llama-server process not active under $AI_USER"
fi

BAD_PERMS=$(find "$MODELS_DIR" -maxdepth 2 -type f \( -name "*.gguf" -o -name "*.safetensors" -o -name "*.onnx" \) ! -perm 0440 2>/dev/null || true)
if [[ -z "$BAD_PERMS" ]]; then
    log_success "[PASS] All model files in $MODELS_DIR are locked at 0440"
else
    log_error "[FAIL] Model files not at 0440:"
    echo "$BAD_PERMS"
    return 1
fi