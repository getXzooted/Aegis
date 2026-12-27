#!/usr/bin/env bash
# TRIGGER: Watch Hyperion staging directory and enqueue verified snapshots into Atlas

atlas_trigger_hyperion_watch() {
    local staging_dir snapshot_file checksum_file stamp_file prompt
    staging_dir="$(_atlas_cfg hyperion_staging_dir /var/lib/aegis/staging/hyperion)"
    snapshot_file="${staging_dir}/hyperion_snapshot.json"
    checksum_file="${staging_dir}/hyperion_snapshot.sha256"
    stamp_file="${ATLAS_BASE}/.hyperion_watch.sum"

    [[ -r "$snapshot_file" && -r "$checksum_file" ]] || return 0

    local current_sum prev_sum=""
    current_sum="$(awk '{print $1}' "$checksum_file" 2>/dev/null || true)"
    [[ -z "$current_sum" ]] && return 0

    [[ -f "$stamp_file" ]] && prev_sum="$(cat "$stamp_file" 2>/dev/null || true)"
    [[ "$current_sum" == "$prev_sum" ]] && return 0

    # Verify the snapshot matches the pushed checksum before handing it to Atlas
    local actual_sum
    actual_sum="$(sha256sum "$snapshot_file" 2>/dev/null | awk '{print $1}' || true)"
    if [[ "$actual_sum" != "$current_sum" ]]; then
        log_warning "[atlas] hyperion_watch: checksum mismatch (expected=${current_sum:0:12}, actual=${actual_sum:0:12}); skipping."
        return 0
    fi

    echo "$current_sum" > "$stamp_file"

    prompt="Audit this Hyperion-Prime cluster snapshot for security risks, posture regressions, or anomalies. Summarize findings concisely."
    _atlas_enqueue_internal "feed" "$snapshot_file" "$prompt" 0 "trigger:hyperion_watch"
}