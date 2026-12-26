#!/bin/bash
# VERIFY PHASE 04: Run enabled YAML prompt-policies via aegis_policies

_aegis_run_prompt_audit() {
    local POLICY_DIR="${AEGIS_ROOT:-/opt/aegis}/policies"
    local POLICIES_LIB="${LIB_DIR:-${AEGIS_ROOT:-/opt/aegis}/lib}/policies/policies.sh"

    if [[ ! -d "$POLICY_DIR" ]]; then
        log_info "No policies directory found at $POLICY_DIR; skipping prompt audit."
        return 0
    fi

    if ! declare -F aegis_policies >/dev/null; then
        if [[ -f "$POLICIES_LIB" ]]; then
            # shellcheck source=/dev/null
            source "$POLICIES_LIB"
        else
            log_error "Policies engine missing: $POLICIES_LIB (skipping prompt audit)"
            return 0
        fi
    fi

    local found=0
    local f enabled name pass_out out
    for f in "${POLICY_DIR}"/*.yml; do
        [[ -e "$f" ]] || continue
        found=1

        enabled="$(yq -r '.enabled // true' "$f" 2>/dev/null || echo "true")"
        name="$(yq -r '.name // ""' "$f" 2>/dev/null || echo "")"
        pass_out="$(yq -r '.pass_output // "No issues found."' "$f" 2>/dev/null || echo "No issues found.")"

        if [[ -z "$name" ]]; then
            log_info "  [SKIP] $(basename "$f") (missing 'name' field)"
            continue
        fi

        if [[ "$enabled" != "true" ]]; then
            log_info "  [SKIP] $name (disabled)"
            continue
        fi

        out="$(aegis_policies --start "$name" 2>/dev/null)" || {
            log_info "  [WARN] $name (execution error or missing target)"
            continue
        }

        if [[ "$out" == *"$pass_out"* ]]; then
            log_success "  [PASS] $name"
        else
            log_info "  [WARN] $name -> $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-120)"
        fi
    done

    if (( found == 0 )); then
        log_info "No prompt-policy YAML files found in $POLICY_DIR."
    fi

    return 0
}

_aegis_run_prompt_audit