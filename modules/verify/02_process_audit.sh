#!/bin/bash
# VERIFY 02: Confirm unprivileged execution and read-only model permissions

if pgrep -u "$AEGIS_SYSTEM_USER" -x llama-server >/dev/null 2>&1; then
    log_success "[PASS] llama-server running under unprivileged user: $AEGIS_SYSTEM_USER"
else
    log_warning "[WARN] llama-server process not active under $AEGIS_SYSTEM_USER"
fi

BAD_PERMS=$(find "$AEGIS_SYSTEM_MODELS_DIR" -maxdepth 2 -type f \
    \( -name "*.gguf" -o -name "*.safetensors" -o -name "*.onnx" -o -name "*.pt" -o -name "*.pth" -o -name "*.bin" \) \
    ! -perm 0440 2>/dev/null || true)

if [[ -z "$BAD_PERMS" ]]; then
    log_success "[PASS] All model files in $AEGIS_SYSTEM_MODELS_DIR are locked at 0440"
else
    log_error "[FAIL] Model files not at 0440:"
    echo "$BAD_PERMS"
    return 1
fi