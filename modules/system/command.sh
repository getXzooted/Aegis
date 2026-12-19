#!/bin/bash
# CORE: Aegis Command Dispatcher

CMD="${1:-help}"
shift || true

if [[ -f "$LIB_DIR/$CMD/$CMD.sh" ]]; then
    source "$LIB_DIR/$CMD/$CMD.sh"
    if declare -F "aegis_$CMD" >/dev/null; then
        "aegis_$CMD" "$@"
    fi
else
    log_error "Aegis: '$CMD' is not a valid command."
    source "$LIB_DIR/help/help.sh"
    aegis_help
    exit 1
fi
