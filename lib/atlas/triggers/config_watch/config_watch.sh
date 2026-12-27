#!/usr/bin/env bash
atlas_trigger_config_watch() {
    command -v inotifywait >/dev/null 2>&1 || return 0
    local changed
    changed="$(inotifywait -t 1 -e modify,attrib,create,delete -q --format '%w%f' \
        /etc/sudoers.d /opt/aegis/config /opt/aegis/models 2>/dev/null || true)"
    [[ -z "$changed" ]] && return 0

    case "$changed" in
        /etc/sudoers.d/*)    _atlas_enqueue_internal "policy" "sudoers_audit" "" 0 "trigger:config_watch" ;;
        /opt/aegis/models/*) _atlas_enqueue_internal "policy" "aegis_perms" "" 0 "trigger:config_watch" ;;
        /opt/aegis/config/*) _atlas_enqueue_internal "policy" "aegis_perms" "" 0 "trigger:config_watch" ;;
    esac
}