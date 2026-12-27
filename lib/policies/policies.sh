#!/usr/bin/env bash
# CORE: Aegis Prompt-Policy Engine
# Path: $LIB_DIR/policies/policies.sh

aegis_policies() {
    local POLICY_DIR="${AEGIS_ROOT:-/opt/aegis}/policies"
    local ACTION=""
    local POLICY_NAME=""
    local TARGET=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --list|-l)
                ACTION="list"
                shift
                ;;
            --start|--run|-s)
                ACTION="start"
                POLICY_NAME="${2:-}"
                shift 2
                ;;
            --target|-t)
                TARGET="${2:-}"
                shift 2
                ;;
            --help|-h)
                cat <<'EOF'
Usage:
  aegis policies --list
  aegis policies --start <policy_name> [--target <file>]
  command | aegis policies --start <policy_name>
EOF
                return 0
                ;;
            *)
                echo "[ERR ] Unknown flag: $1" >&2
                return 1
                ;;
        esac
    done

    if [[ -z "$ACTION" || "$ACTION" == "list" ]]; then
        echo "Available prompt-policies:"
        for f in "${POLICY_DIR}"/*.yml; do
            [[ -e "$f" ]] || continue
            local name desc
            name="$(yq -r '.name' "$f")"
            desc="$(yq -r '.description' "$f")"
            printf "  %-22s %s\n" "$name" "$desc"
        done
        return 0
    fi

    local POLICY_FILE="${POLICY_DIR}/${POLICY_NAME}.yml"
    if [[ -z "$POLICY_NAME" || ! -f "$POLICY_FILE" ]]; then
        echo "[ERR ] Policy not found: $POLICY_NAME ($POLICY_FILE)" >&2
        return 1
    fi

    local TEMP MAX_TOK TASK PASS_OUT DEFAULT_TARGET SOURCE_CMD RULES PROMPT
    TEMP="$(yq -r '.temp // 0.0' "$POLICY_FILE")"
    MAX_TOK="$(yq -r '.max_tokens // 512' "$POLICY_FILE")"
    TASK="$(yq -r '.task' "$POLICY_FILE")"
    PASS_OUT="$(yq -r '.pass_output // "No issues found."' "$POLICY_FILE")"
    DEFAULT_TARGET="$(yq -r '.default_target // ""' "$POLICY_FILE")"
    SOURCE_CMD="$(yq -r '.source_cmd // ""' "$POLICY_FILE")"
    RULES="$(yq -r '.rules[] | "- " + .' "$POLICY_FILE")"

    PROMPT="$(printf '%s\nRules:\n%s\n- If there are no real security issues, output exactly: "%s"\n' \
        "$TASK" "$RULES" "$PASS_OUT")"

    # Call feed directly via LIB_DIR (keeps sourced context clean)
    local FEED_SCRIPT="${LIB_DIR}/feed/feed.sh"
    if [[ -n "$TARGET" ]]; then
        "$FEED_SCRIPT" --plain -t "$TEMP" -n "$MAX_TOK" "$TARGET" "$PROMPT"
    elif [[ ! -t 0 ]]; then
        "$FEED_SCRIPT" --plain -t "$TEMP" -n "$MAX_TOK" "$PROMPT"
    elif [[ -n "$DEFAULT_TARGET" && -f "$DEFAULT_TARGET" ]]; then
        "$FEED_SCRIPT" --plain -t "$TEMP" -n "$MAX_TOK" "$DEFAULT_TARGET" "$PROMPT"
    elif [[ -n "$SOURCE_CMD" ]]; then
        bash -c "$SOURCE_CMD" | "$FEED_SCRIPT" --plain -t "$TEMP" -n "$MAX_TOK" "$PROMPT"
    else
        echo "[ERR ] No target file, source_cmd, or stdin provided for policy '$POLICY_NAME'." >&2
        return 1
    fi
}