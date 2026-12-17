#!/bin/bash
# CORE: Generic Modular Phase Execution Engine
# Usage: run_phase "<phase_label>" "<directory_of_scripts>"

function run_phase() {
    local phase_name="$1"
    local phase_dir="$2"

    if [[ ! -d "$phase_dir" ]]; then
        log_error "Phase directory missing: $phase_dir"
        return 1
    fi

    log_step "Starting phase: $phase_name"

    for script in "$phase_dir"/*.sh; do
        [[ -e "$script" ]] || continue
        local step_name
        step_name="$(basename "$script")"
        log_info "Executing [$phase_name] -> $step_name"
        if ! source "$script"; then
            log_error "Step failed: $step_name (aborting $phase_name)"
            return 1
        fi
    done

    log_success "Phase complete: $phase_name"
}
