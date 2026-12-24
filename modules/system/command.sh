#!/bin/bash
# CORE: Aegis Command Dispatcher

if [[ -z "${LIB_DIR:-}" ]]; then
    echo "[ERR ] LIB_DIR is unset. Source env.sh before invoking command.sh." >&2
    exit 1
fi

CMD="${1:-help}"
shift || true

TARGET_SCRIPT="$LIB_DIR/$CMD/$CMD.sh"

if [[ -f "$TARGET_SCRIPT" ]]; then
    source "$TARGET_SCRIPT" "$@"
    if declare -F "aegis_$CMD" >/dev/null; then
        "aegis_$CMD" "$@"
    else
        log_error "Command script '$TARGET_SCRIPT' does not define function 'aegis_$CMD'."
        exit 1
    fi
else
    log_error "Aegis: '$CMD' is not a valid command."
    source "$LIB_DIR/help/help.sh"
    aegis_help
    exit 1
fi