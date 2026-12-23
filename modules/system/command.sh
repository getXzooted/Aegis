#!/bin/bash
# CORE: Aegis Command Dispatcher

CMD="${1:-help}"
shift || true

TARGET_SCRIPT="$LIB_DIR/$CMD/$CMD.sh"

if [[ -f "$TARGET_SCRIPT" ]]; then
    source "$TARGET_SCRIPT"
    if declare -F "aegis_$CMD" >/dev/null; then
        "aegis_$CMD" "$@"
    fi
else
    log_error "Aegis: '$CMD' is not a valid command."
    source "$LIB_DIR/help/help.sh"
    aegis_help
    exit 1
fi
