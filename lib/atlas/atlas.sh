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
    ATLAS_STATE="$(_atlas_cfg state_file "$ATLAS_BASE/state.json")"
    ATLAS_DECISIONS="$ATLAS_BASE/decisions.jsonl"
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

    local yq_bin ep_host ep_port
    yq_bin="$(command -v yq 2>/dev/null || echo "/usr/local/bin/yq")"
    ep_host="$("$yq_bin" e ".llm_endpoints.${tool}.host // .llm_endpoints.default.host // \"127.0.0.1\"" "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo "127.0.0.1")"
    ep_port="$("$yq_bin" e ".llm_endpoints.${tool}.port // .llm_endpoints.default.port // \"8080\"" "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo "8080")"

    # shellcheck source=/dev/null
    source "$script"
    if declare -F "atlas_tool_${tool}" >/dev/null; then
        AEGIS_RUNTIME_BIND_HOST="$ep_host" AEGIS_RUNTIME_BIND_PORT="$ep_port" "atlas_tool_${tool}" "$@"
    else
        log_error "[atlas] Tool '$tool' missing function: atlas_tool_${tool}"
        return 1
    fi
}

_atlas_enqueue_internal() {
    local tool="$1" arg1="$2" arg2="$3" depth="${4:-0}" parent_id="${5:-}"
    local id job_tmp job_final
    id="$(date +%Y%m%d_%H%M%S)_$RANDOM"
    job_tmp="$ATLAS_QUEUE/.${id}.tmp"
    job_final="$ATLAS_QUEUE/${id}.json"
    jq -n \
        --arg id "$id" \
        --arg tool "$tool" \
        --arg arg1 "$arg1" \
        --arg arg2 "$arg2" \
        --argjson depth "$depth" \
        --arg parent "$parent_id" \
        --arg ts "$(date -Is)" \
        '{id: $id, tool: $tool, arg1: $arg1, arg2: $arg2, depth: $depth, parent: $parent, queued_at: $ts, status: "queued"}' \
        > "$job_tmp"
    mv "$job_tmp" "$job_final"
    log_info "[atlas] Chained job: ${id}.json (tool=$tool, depth=$depth, parent=$parent_id)"
}

_atlas_chain_job() {
    local tool="$1" arg1="$2" out_text="$3" depth="$4" job_id="$5"
    local max_depth next_depth
    max_depth="$(_atlas_cfg max_chain_depth 2)"
    next_depth=$((depth + 1))

    if (( depth >= max_depth )); then
        log_warning "[atlas] Chain guard: '$job_id' hit max_chain_depth ($max_depth); stopping."
        return 0
    fi

    # 1. Generic policy-fail follow-up
    if [[ "$tool" == "policy" ]]; then
        local pass_out="No issues found."
        local pfile="$AEGIS_ROOT/policies/${arg1}.yml"
        if [[ -f "$pfile" ]]; then
            pass_out="$(yq -r '.pass_output // "No issues found."' "$pfile" 2>/dev/null || echo "No issues found.")"
        fi

        if [[ -n "$out_text" && "$out_text" != *"$pass_out"* ]]; then
            local chain_enabled follow_tool follow_prompt
            chain_enabled="$(yq -r '.chains.on_policy_fail.enabled // false' "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo false)"
            if [[ "$chain_enabled" == "true" ]]; then
                follow_tool="$(yq -r '.chains.on_policy_fail.follow_up_tool // "query"' "$CONFIG_DIR/atlas.yml")"
                follow_prompt="$(yq -r '.chains.on_policy_fail.follow_up_prompt // "Explain this finding:"' "$CONFIG_DIR/atlas.yml")"
                _atlas_enqueue_internal "$follow_tool" "${follow_prompt} ${out_text:0:800}" "" "$next_depth" "$job_id"
            fi
        fi
    fi

    # 2. Explicit config-driven chain rules
    if [[ -f "$CONFIG_DIR/atlas.yml" ]]; then
        local rule_count
        rule_count="$(yq -r '.chains.rules | length // 0' "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo 0)"
        for ((i = 0; i < rule_count; i++)); do
            local m_tool m_arg1 unless_str enq_tool enq_arg1
            m_tool="$(yq -r ".chains.rules[$i].match_tool // \"\"" "$CONFIG_DIR/atlas.yml")"
            m_arg1="$(yq -r ".chains.rules[$i].match_arg1 // \"\"" "$CONFIG_DIR/atlas.yml")"
            unless_str="$(yq -r ".chains.rules[$i].unless_contains // \"\"" "$CONFIG_DIR/atlas.yml")"
            enq_tool="$(yq -r ".chains.rules[$i].enqueue_tool // \"\"" "$CONFIG_DIR/atlas.yml")"
            enq_arg1="$(yq -r ".chains.rules[$i].enqueue_arg1 // \"\"" "$CONFIG_DIR/atlas.yml")"

            [[ "$m_tool" != "$tool" ]] && continue
            [[ -n "$m_arg1" && "$m_arg1" != "$arg1" ]] && continue
            [[ -n "$unless_str" && "$out_text" == *"$unless_str"* ]] && continue
            [[ -z "$enq_tool" ]] && continue

            _atlas_enqueue_internal "$enq_tool" "$enq_arg1" "" "$next_depth" "$job_id"
        done
    fi
}

_atlas_state_init() {
    if [[ ! -f "$ATLAS_STATE" ]]; then
        jq -n --arg ts "$(date -Is)" \
            '{posture: "healthy", last_updated: $ts, policies: {}, cooldowns: {}}' \
            > "$ATLAS_STATE"
    fi
}

# Updates state.json for policy runs and prints: "<prev_status> <new_status> <streak>"
_atlas_state_update() {
    local policy="$1" status="$2" summary="${3:-}"
    _atlas_state_init

    local prev_status prev_streak new_streak posture ts tmp
    ts="$(date -Is)"
    prev_status="$(jq -r --arg p "$policy" '.policies[$p].status // "unknown"' "$ATLAS_STATE")"
    prev_streak="$(jq -r --arg p "$policy" '.policies[$p].streak // 0' "$ATLAS_STATE")"

    if [[ "$prev_status" == "$status" ]]; then
        new_streak=$((prev_streak + 1))
    else
        new_streak=1
    fi

    tmp="$(mktemp "$ATLAS_BASE/.state.XXXXXX")"
    jq \
        --arg p "$policy" \
        --arg st "$status" \
        --argjson sk "$new_streak" \
        --arg sum "${summary:0:300}" \
        --arg ts "$ts" \
        '
        .last_updated = $ts |
        .policies[$p] = {
            status: $st,
            streak: $sk,
            last_run: $ts,
            summary: $sum
        } |
        .posture = (if any(.policies[]; .status == "fail") then "degraded" else "healthy" end)
        ' "$ATLAS_STATE" > "$tmp" && mv "$tmp" "$ATLAS_STATE"

    echo "$prev_status $status $new_streak"
}

_atlas_log_decision() {
    local job_id="$1" policy="$2" prev_st="$3" cur_st="$4" streak="$5" gate="$6" action="$7" target="${8:-}" reason="${9:-}"
    jq -cn \
        --arg ts "$(date -Is)" \
        --arg job "$job_id" \
        --arg policy "$policy" \
        --arg prev "$prev_st" \
        --arg cur "$cur_st" \
        --argjson streak "$streak" \
        --arg gate "$gate" \
        --arg action "$action" \
        --arg target "$target" \
        --arg reason "$reason" \
        '{ts:$ts, job:$job, policy:$policy, prev:$prev, cur:$cur, streak:$streak, gate:$gate, action:$action, target:$target, reason:$reason}' \
        >> "$ATLAS_DECISIONS"
}

_atlas_decide() {
    local tool="$1" arg1="$2" out_text="$3" depth="$4" job_id="$5"
    local max_depth next_depth
    max_depth="$(_atlas_cfg max_chain_depth 2)"
    next_depth=$((depth + 1))

    if (( depth >= max_depth )); then
        log_warning "[atlas] Chain guard: '$job_id' hit max_chain_depth ($max_depth); stopping."
        _atlas_log_decision "$job_id" "$arg1" "unknown" "unknown" 0 "chain_guard" "stop" "" "hit max_chain_depth ($max_depth)"
        return 0
    fi

    # Only update state & run decision gate on policy outputs
    [[ "$tool" != "policy" ]] && return 0

    local pass_out="No issues found."
    local pfile="$AEGIS_ROOT/policies/${arg1}.yml"
    if [[ -f "$pfile" ]]; then
        pass_out="$(yq -r '.pass_output // "No issues found."' "$pfile" 2>/dev/null || echo "No issues found.")"
    fi

    local new_status="fail"
    [[ -n "$out_text" && "$out_text" == *"$pass_out"* ]] && new_status="pass"

    local state_line prev_status cur_status streak
    state_line="$(_atlas_state_update "$arg1" "$new_status" "$out_text")"
    read -r prev_status cur_status streak <<< "$state_line"
    log_info "[atlas] State: policy='$arg1' $prev_status -> $cur_status (streak=$streak)"

    # Tier 1: Deterministic Gate
    if [[ "$cur_status" == "pass" ]]; then
        if [[ "$prev_status" == "fail" ]]; then
            log_success "[atlas] Recovery detected: '$arg1' returned to pass."
            _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "deterministic" "recover" "" "returned to pass"
        else
            _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "deterministic" "noop" "" "policy passed"
        fi
        return 0
    fi

    # Cooldown deduplication check
    local now_epoch cd_sec last_cd cd_key remaining
    now_epoch="$(date +%s)"
    cd_sec="$(yq -r '.decision.alert_cooldown_sec // 1800' "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo 1800)"
    cd_key="${arg1}_escalate"
    last_cd="$(jq -r --arg k "$cd_key" '.cooldowns[$k] // 0' "$ATLAS_STATE")"

    if (( now_epoch - last_cd < cd_sec )); then
        remaining=$((cd_sec - (now_epoch - last_cd)))
        log_info "[atlas] Cooldown active for '$arg1' (${remaining}s left); skipping escalation."
        _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "cooldown" "skip" "" "${remaining}s left"
        return 0
    fi

    # Record cooldown timestamp
    local tmp
    tmp="$(mktemp "$ATLAS_BASE/.state.XXXXXX")"
    jq --arg k "$cd_key" --argjson t "$now_epoch" '.cooldowns[$k] = $t' "$ATLAS_STATE" > "$tmp" && mv "$tmp" "$ATLAS_STATE"

    # Tier 2: Constrained LLM Planner (only when enabled & streak threshold met)
    local planner_enabled esc_streak
    planner_enabled="$(yq -r '.decision.planner_enabled // false' "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo false)"
    esc_streak="$(yq -r '.decision.escalate_streak // 2' "$CONFIG_DIR/atlas.yml" 2>/dev/null || echo 2)"

    if [[ "$planner_enabled" == "true" && "$streak" -ge "$esc_streak" ]]; then
        local state_snap prompt raw_resp json_resp action p_tool p_arg1 p_reason
        state_snap="$(jq -c '{posture, policies}' "$ATLAS_STATE")"
        prompt="You are Atlas, an offline security auditor. Return ONLY valid JSON with keys: action (enqueue|noop), tool (policy|query|feed), arg1 (string), reason (string). State: ${state_snap}. Latest finding for ${arg1}: ${out_text:0:400}"
        raw_resp="$(aegis query "$prompt" 2>/dev/null || true)"
        json_resp="$(printf '%s' "$raw_resp" | grep -oE '\{[^{}]*\}' | tail -n 1 || true)"

        if [[ -n "$json_resp" ]] && jq -e . >/dev/null 2>&1 <<< "$json_resp"; then
            action="$(jq -r '.action // "noop"' <<< "$json_resp")"
            p_tool="$(jq -r '.tool // ""' <<< "$json_resp")"
            p_arg1="$(jq -r '.arg1 // ""' <<< "$json_resp")"
            p_reason="$(jq -r '.reason // ""' <<< "$json_resp")"

            if [[ "$action" == "enqueue" && -f "$ATLAS_TOOLS_DIR/$p_tool/$p_tool.sh" && -n "$p_arg1" ]]; then
                log_info "[atlas] Planner decision: enqueue tool='$p_tool' arg1='$p_arg1' ($p_reason)"
                _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "planner" "enqueue" "${p_tool}:${p_arg1}" "$p_reason"
                _atlas_enqueue_internal "$p_tool" "$p_arg1" "" "$next_depth" "$job_id"
                return 0
            else
                log_info "[atlas] Planner decision: noop ($p_reason)"
                _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "planner" "noop" "" "$p_reason"
                return 0
            fi
        else
            log_warning "[atlas] Planner returned invalid JSON; falling back to static rules."
            _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "planner" "invalid_json" "" "falling back to static rules"
        fi
    fi

    # Fallback: existing static rules in _atlas_chain_job
    _atlas_log_decision "$job_id" "$arg1" "$prev_status" "$cur_status" "$streak" "static_chain" "fallback" "$arg1" "running static chain rules"
    _atlas_chain_job "$tool" "$arg1" "$out_text" "$depth" "$job_id"
}

_atlas_exec_job() {
    local job_file="$1"
    local name running_file out_file out_text
    name="$(basename "$job_file")"
    running_file="$ATLAS_RUNNING/$name"
    mv "$job_file" "$running_file"

    local tool arg1 arg2 depth
    tool="$(jq -r --arg d "$ATLAS_DEFAULT_TOOL" '.tool // $d' "$running_file")"
    arg1="$(jq -r '.arg1 // .prompt // .policy // .target // ""' "$running_file")"
    arg2="$(jq -r '.arg2 // ""' "$running_file")"
    depth="$(jq -r '.depth // 0' "$running_file")"

    log_info "[atlas] Running job '$name' -> tool='$tool' (depth=$depth)"
    _atlas_thermal_guard

    if out_file="$(mktemp /tmp/atlas-out.XXXXXX)"; then
        if _atlas_dispatch_tool "$tool" "$arg1" "$arg2" >"$out_file" 2>&1; then
            out_text="$(cat "$out_file")"
            jq --arg out "$out_text" --arg ts "$(date -Is)" \
                '.status = "done" | .completed_at = $ts | .output = $out' \
                "$running_file" > "$ATLAS_DONE/$name"
            rm -f "$running_file"
            log_success "[atlas] Job done: $name"
            [[ "${ATLAS_VERBOSE:-0}" -eq 1 ]] && cat "$out_file"
            _atlas_decide "$tool" "$arg1" "$out_text" "$depth" "$name"
            rm -f "$out_file"
        else
            out_text="$(cat "$out_file")"
            jq --arg out "$out_text" --arg ts "$(date -Is)" \
                '.status = "failed" | .completed_at = $ts | .error = $out' \
                "$running_file" > "$ATLAS_FAILED/$name"
            rm -f "$running_file"
            log_error "[atlas] Job failed: $name"
            [[ "${ATLAS_VERBOSE:-0}" -eq 1 ]] && cat "$out_file"
            rm -f "$out_file"
        fi
    fi
}

_atlas_run_triggers() {
    local tdir="$LIB_DIR/atlas/triggers"
    [[ -d "$tdir" ]] || return 0
    for t in "$tdir"/*; do
        [[ -d "$t" ]] || continue
        local tname tscript
        tname="$(basename "$t")"
        tscript="$t/$tname.sh"
        [[ -f "$tscript" ]] || continue
        # shellcheck source=/dev/null
        source "$tscript"
        declare -F "atlas_trigger_${tname}" >/dev/null && "atlas_trigger_${tname}"
    done
}

aegis_atlas() {
    _atlas_dirs
    local cmd="${1:-status}"
    shift || true

    case "$cmd" in
        status)
            local q r d f temp posture="unknown"
            q="$(find "$ATLAS_QUEUE" -maxdepth 1 -name '*.json' | wc -l)"
            r="$(find "$ATLAS_RUNNING" -maxdepth 1 -name '*.json' | wc -l)"
            d="$(find "$ATLAS_DONE" -maxdepth 1 -name '*.json' | wc -l)"
            f="$(find "$ATLAS_FAILED" -maxdepth 1 -name '*.json' | wc -l)"
            temp="$(awk '{printf "%.1fC", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo "N/A")"
            [[ -f "$ATLAS_STATE" ]] && posture="$(jq -r '.posture // "unknown"' "$ATLAS_STATE")"
            printf "ATLAS | POSTURE: %s | QUEUE: %d | RUNNING: %d | DONE: %d | FAILED: %d | TEMP: %s\n" \
                "$posture" "$q" "$r" "$d" "$f" "$temp"
            ;;
        history)
            local limit="${1:-20}"
            if [[ ! -f "$ATLAS_DECISIONS" ]]; then
                log_info "[atlas] No decision history yet ($ATLAS_DECISIONS)."
                return 0
            fi
            log_step "[atlas] Decision history (last $limit):"
            jq -r '"\(.ts) | \(.policy) (\(.prev)->\(.cur), s=\(.streak)) | [\(.gate)] -> \(.action) \(.target) | \(.reason)"' \
                "$ATLAS_DECISIONS" | tail -n "$limit"
            ;;
        tools)
            log_step "Available Atlas tools:"
            for t in "$ATLAS_TOOLS_DIR"/*; do
                [[ -d "$t" ]] && printf "  - %s\n" "$(basename "$t")"
            done
            ;;
        add)
            local tool="$ATLAS_DEFAULT_TOOL" arg1="" arg2="" matched_tool=0
            if [[ $# -ge 1 && -f "$ATLAS_TOOLS_DIR/$1/$1.sh" ]]; then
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
        install)
            # shellcheck source=/dev/null
            source "$LIB_DIR/atlas/install.sh"
            _atlas_install
            ;;
        run)
            _atlas_run_triggers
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
        start)
            log_step "[atlas] Starting continuous worker loop (poll=${ATLAS_POLL}s)..."
            while true; do
                _atlas_run_triggers
                local job
                job="$(find "$ATLAS_QUEUE" -maxdepth 1 -name '*.json' | sort | head -n 1 || true)"
                if [[ -n "$job" ]]; then
                    _atlas_exec_job "$job"
                else
                    sleep "$ATLAS_POLL"
                fi
            done
            ;;
        stop)
            if systemctl is-active --quiet aegis-atlas.service; then
                systemctl stop aegis-atlas.service
                log_success "[atlas] Stopped aegis-atlas.service"
            else
                log_info "[atlas] aegis-atlas.service is not running."
            fi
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
  status                      Show queue/running/done/failed counts + CPU temp
  history [n]                 Show recent decision log entries (default: 20)
  tools                       List registered tools in lib/atlas/tools/
  add [tool] [arg1] [arg2]    Enqueue a job (default tool from config/atlas.yml)
  list                        List completed and failed jobs
  show <job_id|latest>        Display details and output for a job
  run                         Drain all currently queued jobs, then exit
  start                       Run triggers and drain queue continuously (systemd)
  stop                        Stop aegis-atlas.service if running
EOF
            ;;
    esac
}