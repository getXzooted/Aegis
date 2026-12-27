#!/usr/bin/env bash
atlas_trigger_periodic_audit() {
    local interval_sec="${1:-3600}"
    local policy="${2:-open_ports}"
    local stamp_file="$ATLAS_BASE/.last_${policy}"
    local now last=0
    now="$(date +%s)"
    [[ -f "$stamp_file" ]] && last="$(cat "$stamp_file" 2>/dev/null || echo 0)"

    if (( now - last >= interval_sec )); then
        echo "$now" > "$stamp_file"
        _atlas_enqueue_internal "policy" "$policy" "" 0 "trigger:periodic_audit"
    fi
}