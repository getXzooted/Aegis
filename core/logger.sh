#!/bin/bash
# CORE: Standardized Logging Interface (Console + Persistent Audit Log)

AEGIS_LOG_DIR="${AEGIS_LOG_DIR:-/var/log/aegis}"
AEGIS_LOG_FILE="${AEGIS_LOG_FILE:-$AEGIS_LOG_DIR/aegis.log}"
AEGIS_LOG_ENABLE_FILE="${AEGIS_LOG_ENABLE_FILE:-true}"

_aegis_log_init() {
    [[ "$AEGIS_LOG_ENABLE_FILE" == "true" ]] || return 1
    if [[ ! -d "$AEGIS_LOG_DIR" ]]; then
        mkdir -p "$AEGIS_LOG_DIR" 2>/dev/null || return 1
        chmod 0750 "$AEGIS_LOG_DIR" 2>/dev/null || true
    fi
    if [[ ! -e "$AEGIS_LOG_FILE" ]]; then
        touch "$AEGIS_LOG_FILE" 2>/dev/null || return 1
        chmod 0640 "$AEGIS_LOG_FILE" 2>/dev/null || true
    fi
    [[ -w "$AEGIS_LOG_FILE" ]]
}

_aegis_log() {
    local level="$1"
    local color="$2"
    local stream="$3"
    shift 3
    local msg="$*"
    local ts
    ts="$(date -Is)"

    # Console output (colored)
    if [[ "$stream" == "stderr" ]]; then
        printf "%b[%s]\033[0m %s\n" "$color" "$level" "$msg" >&2
    else
        if [[ "$level" == "STEP" ]]; then
            printf "\n%b[%s]\033[0m %s\n" "$color" "$level" "$msg"
        else
            printf "%b[%s]\033[0m %s\n" "$color" "$level" "$msg"
        fi
    fi

    # Persistent file log (plain text, timestamped)
    if _aegis_log_init; then
        printf "%s [%-4s] %s\n" "$ts" "$level" "$msg" >> "$AEGIS_LOG_FILE" 2>/dev/null || true
    fi
}

log_step()    { _aegis_log "STEP" "\033[1;34m" "stdout" "$*"; }
log_info()    { _aegis_log "INFO" "\033[0;36m" "stdout" "$*"; }
log_success() { _aegis_log " OK " "\033[0;32m" "stdout" "$*"; }
log_warning() { _aegis_log "WARN" "\033[1;33m" "stdout" "$*"; }
log_error()   { _aegis_log "ERR " "\033[0;31m" "stderr" "$*"; }