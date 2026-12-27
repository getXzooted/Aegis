#!/usr/bin/env bash
atlas_trigger_config_watch() {
    local stamp_file="$ATLAS_BASE/.config_watch.sum"
    local current prev=""

    current="$(find /etc/sudoers.d /opt/aegis/config /opt/aegis/models -maxdepth 2 \
        -printf '%p %T@ %s %m\n' 2>/dev/null | sort | sha256sum | awk '{print $1}')"

    [[ -f "$stamp_file" ]] && prev="$(cat "$stamp_file" 2>/dev/null || true)"

    if [[ -n "$current" && "$current" != "$prev" ]]; then
        echo "$current" > "$stamp_file"
        # Skip enqueue on very first baseline run
        [[ -n "$prev" ]] && _atlas_enqueue_internal "policy" "aegis_perms" "" 0 "trigger:config_watch"
    fi
}