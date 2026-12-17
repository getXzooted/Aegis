#!/bin/bash
# CORE: Aegis Command Dispatcher

CMD="${1:-help}"
shift || true

if [[ -f "$LIB_DIR/$CMD/$CMD.sh" ]]; then
    source "$LIB_DIR/$CMD/$CMD.sh"
    "aegis_$CMD" "$@"
else
    log_error "Aegis: '$CMD' is not a valid command."
    source "$LIB_DIR/help/help.sh"
    aegis_help
    exit 1
fi
