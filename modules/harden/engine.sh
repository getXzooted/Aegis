#!/bin/bash
# HARDEN ENGINE: Sequentially executes kernel, network, filesystem, and service phases

function run_hardening_engine() {
    local base="$MODULES_DIR/harden"
    for phase in kernel network filesystem service; do
        run_phase "Harden:$phase" "$base/$phase" || return 1
    done
    log_success "All Aegis hardening phases applied."
}
