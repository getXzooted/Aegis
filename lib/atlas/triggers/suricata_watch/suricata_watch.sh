#!/usr/bin/env bash
# TRIGGER: Stream new Suricata alert lines from Hyperion staging into Atlas queue via line cursor

atlas_trigger_suricata_watch() {
    local staging_dir alert_file cursor_file last_line total_lines new_lines alert_tmp
    staging_dir="$(_atlas_cfg hyperion_staging_dir /var/lib/aegis/staging/hyperion)"
    alert_file="${staging_dir}/suricata_alerts.jsonl"
    cursor_file="${ATLAS_BASE}/.suricata_watch.line"

    [[ -s "$alert_file" ]] || return 0

    last_line=0
    [[ -f "$cursor_file" ]] && last_line="$(cat "$cursor_file" 2>/dev/null || echo 0)"
    total_lines="$(wc -l < "$alert_file" 2>/dev/null || echo 0)"

    # Handle log rotation / truncation cleanly
    if (( total_lines < last_line )); then
        last_line=0
    fi

    (( total_lines <= last_line )) && return 0

    # Grab up to 25 new alerts per poll cycle so queue stays responsive
    local end_line=$((last_line + 25))
    (( end_line > total_lines )) && end_line=$total_lines

    alert_tmp="${ATLAS_BASE}/.suricata_batch_${last_line}_${end_line}.jsonl"
    sed -n "$((last_line + 1)),${end_line}p" "$alert_file" | grep -v '^[[:space:]]*$' > "$alert_tmp"

    if [[ -s "$alert_tmp" ]]; then
        _atlas_enqueue_internal "feed" "$alert_tmp" \
            "Triage these Suricata IDS alerts. Identify severity, source/dest IPs, signatures, and immediate remediation." \
            0 "trigger:suricata_watch"
    else
        rm -f "$alert_tmp"
    fi

    echo "$end_line" > "$cursor_file"
}