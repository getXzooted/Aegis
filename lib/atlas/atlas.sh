#!/usr/bin/env bash
# LIB: Aegis Atlas Harness (Event/File-Queue + Pluggable Tool Engine)

_atlas_cfg() {
    local key="$1" default="$2"
    local yq_bin
    yq_bin="$(command -v yq 2>/dev/null || echo "/usr/local/bin/yq")"
    if [[ -x "$yq_bin" && -f "$CONFIG_DIR/atlas.yml" ]]; then
        "$yq_bin" e ".atlas.${key} // \"${default}\"" "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo "$default"
    else
        echo "$default"
    fi
}

_atlas_dirs() {
    ATLAS_BASE="$(_atlas_cfg base_dir /var/lib/aegis/atlas)"
    ATLAS_QUEUE="$(_atlas_cfg queue_dir "$ATLAS_BASE/queue")"
    ATLAS_RUNNING="$(_atlas_cfg running_dir "$ATLAS_BASE/running")"
    ATLAS_DONE="$(_atlas_cfg done_dir "$ATLAS_BASE/done")"
    ATLAS_FAILED="$(_atlas_cfg failed_dir "$ATLAS_BASE/failed")"
    ATLAS_POLL="$(_atlas_cfg poll_sec 5)"
    ATLAS_MAX_TEMP="$(_atlas_cfg max_temp_c 78)"
    ATLAS_COOLDOWN="$(_atlas_cfg cooldown_sec 45)"
    ATLAS_DEFAULT_TOOL="$(_atlas_cfg default_tool query)"
    ATLAS_TOOLS_DIR="$LIB_DIR/atlas/tools"
    mkdir -p "$ATLAS_QUEUE" "$ATLAS_RUNNING" "$ATLAS_DONE" "$ATLAS_FAILED"
}

_atlas_thermal_guard() {
    local t
    t="$(awk '{printf "%d", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0)"
    if (( t >= ATLAS_MAX_TEMP )); then
        log_warning "[atlas] CPU at ${t}C (>= ${ATLAS_MAX_TEMP}C). Cooling ${ATLAS_COOLDOWN}s..."
        sleep "$ATLAS_COOLDOWN"
    fi
}

# Mirrors modules/system/command.sh: loads tools/<name>/<name>.sh -> atlas_tool_<name>
_atlas_dispatch_tool() {
    local tool="$1"
    shift || true
    local script="$ATLAS_TOOLS_DIR/$tool/$tool.sh"

    if [[ ! -f "$script" ]]; then
        log_error "[atlas] Unknown tool '$tool' (expected $script)"
        return 1
    fi

    # shellcheck source=/dev/null
    source "$script"
    if declare -F "atlas_tool_${tool}" >/dev/null; then
        "atlas_tool_${tool}" "$@"
    else
        log_error "[atlas] Tool '$tool' missing function: atlas_tool_${tool}"
        return 1
    fi
}

_atlas_exec_job() {
    local job_file="$1"
    local name running_file out_file
    name="$(basename "$job_file")"
    running_file="$ATLAS_RUNNING/$name"
    mv "$job_file" "$running_file"

    local tool arg1 arg2
    tool="$(jq -r --arg d "$ATLAS_DEFAULT_TOOL" '.tool // $d' "$running_file")"
    arg1="$(jq -r '.arg1 // .prompt // .policy // .target // ""' "$running_file")"
    arg2="$(jq -r '.arg2 // ""' "$running_file")"

    log_info "[atlas] Running job '$name' -> tool='$tool'"
    _atlas_thermal_guard

    if out_file="$(mktemp /tmp/atlas-out.XXXXXX)"; then
        if _atlas_dispatch_tool "$tool" "$arg1" "$arg2" >"$out_file" 2>&1; then
            jq --arg out "$(cat "$out_file")" --arg ts "$(date -Is)" \
                '.status = "done" | .completed_at = $ts | .output = $out' \
                "$running_file" > "$ATLAS_DONE/$name"
            log_success "[atlas] Job done: $name"
            [[ "${ATLAS_VERBOSE:-0}" -eq 1 ]] && cat "$out_file"
            rm -f "$running_file" "$out_file"
        else
            jq --arg out "$(cat "$out_file")" --arg ts "$(date -Is)" \
                '.status = "failed" | .completed_at = $ts | .error = $out' \
                "$running_file" > "$ATLAS_FAILED/$name"
            rm -f "$running_file" "$out_file"
            log_error "[atlas] Job failed: $name"
        fi
    fi
}

aegis_atlas() {
    _atlas_dirs
    local cmd="${1:-status}"
    shift || true

    case "$cmd" in
        status)
            local q r d f temp
            q="$(find "$ATLAS_QUEUE" -maxdepth 1 -name '*.json' | wc -l)"
            r="$(find "$ATLAS_RUNNING" -maxdepth 1 -name '*.json' | wc -l)"
            d="$(find "$ATLAS_DONE" -maxdepth 1 -name '*.json' | wc -l)"
            f="$(find "$ATLAS_FAILED" -maxdepth 1 -name '*.json' | wc -l)"
            temp="$(awk '{printf "%.1fC", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo "N/A")"
            printf "ATLAS | QUEUE: %d | RUNNING: %d | DONE: %d | FAILED: %d | TEMP: %s\n" \
                "$q" "$r" "$d" "$f" "$temp"
            ;;
        tools)
            log_step "Available Atlas tools:"
            for t in "$ATLAS_TOOLS_DIR"/*; do
                [[ -d "$t" ]] && printf "  - %s\n" "$(basename "$t")"
            done
            ;;
        add)
            local tool="$ATLAS_DEFAULT_TOOL" arg1="" arg2=""
            if [[ $# -ge 2 && -f "$ATLAS_TOOLS_DIR/$1/$1.sh" ]]; then
                tool="$1"; arg1="${2:-}"; arg2="${3:-}"; matched_tool=1
            else
                arg1="${1:-}"
            fi
            if (( matched_tool == 0 )) && [[ -z "$arg1" ]]; then
                log_error "Usage: aegis atlas add [tool] [\"<arg1>\"] [\"<arg2>\"]"
                return 1
            fi
            local id job_tmp job_final
            id="$(date +%Y%m%d_%H%M%S)_$RANDOM"
            job_tmp="$ATLAS_QUEUE/.${id}.tmp"
            job_final="$ATLAS_QUEUE/${id}.json"
            jq -n --arg id "$id" --arg tool "$tool" --arg arg1 "$arg1" --arg arg2 "$arg2" --arg ts "$(date -Is)" \
                '{id: $id, tool: $tool, arg1: $arg1, arg2: $arg2, queued_at: $ts, status: "queued"}' > "$job_tmp"
            mv "$job_tmp" "$job_final"
            log_success "[atlas] Queued job: ${id}.json (tool=$tool)"
            ;;
        run-once)
            local count=0 job
            while true; do
                job="$(find "$ATLAS_QUEUE" -maxdepth 1 -name '*.json' | sort | head -n 1 || true)"
                [[ -z "$job" ]] && break
                ATLAS_VERBOSE=1
                _atlas_exec_job "$job"
                count=$((count + 1))
            done
            log_info "[atlas] Drain complete: processed $count job(s)."
            ;;
        loop)
            log_step "[atlas] Starting continuous worker loop (poll=${ATLAS_POLL}s)..."
            while true; do
                local job
                job="$(find "$ATLAS_QUEUE" -maxdepth 1 -name '*.json' | sort | head -n 1 || true)"
                if [[ -n "$job" ]]; then
                    _atlas_exec_job "$job"
                else
                    sleep "$ATLAS_POLL"
                fi
            done
            ;;
        list)
            local dir_name dir_path
            for dir_name in done failed; do
                dir_path="$ATLAS_BASE/$dir_name"
                [[ -d "$dir_path" ]] || continue
                log_step "[atlas] $dir_name:"
                local found=0
                for jf in "$dir_path"/*.json; do
                    [[ -f "$jf" ]] || continue
                    found=1
                    jq -r '"  \(.id) | tool=\(.tool) | \(.completed_at // "") | \(.arg1)"' "$jf"
                done
                (( found == 0 )) && echo "  (none)"
            done
            ;;
        show)
            local job_id="${1:-}"
            if [[ -z "$job_id" ]]; then
                log_error "Usage: aegis atlas show <job_id|latest>"
                return 1
            fi
            local target=""
            if [[ "$job_id" == "latest" ]]; then
                target="$(ls -t "$ATLAS_DONE"/*.json "$ATLAS_FAILED"/*.json 2>/dev/null | head -n 1 || true)"
            else
                [[ -f "$ATLAS_DONE/${job_id}.json" ]] && target="$ATLAS_DONE/${job_id}.json"
                [[ -z "$target" && -f "$ATLAS_FAILED/${job_id}.json" ]] && target="$ATLAS_FAILED/${job_id}.json"
                [[ -z "$target" && -f "$ATLAS_DONE/${job_id}" ]] && target="$ATLAS_DONE/${job_id}"
                [[ -z "$target" && -f "$ATLAS_FAILED/${job_id}" ]] && target="$ATLAS_FAILED/${job_id}"
            fi
            if [[ -z "$target" || ! -f "$target" ]]; then
                log_error "[atlas] Job not found: $job_id"
                return 1
            fi
            jq -r '"ID:     \(.id)\nSTATUS: \(.status)\nTOOL:   \(.tool)\nINPUT:  \(.arg1)\nDONE:   \(.completed_at // "N/A")\n---\n\(.output // .error // "")"' "$target"
            ;;
        *)
            cat <<'EOF'
Usage: aegis atlas <command>

Commands:
  status                    Show queue/running/done/failed counts + CPU temp
  tools                     List registered tools in lib/atlas/tools/
  add [tool] <arg1> [arg2]  Enqueue a job (default tool from config/atlas.yml)
  run-once                  Drain all currently queued jobs, then exit
  loop                      Run continuously (for systemd service)
EOF
            ;;
    esac
}