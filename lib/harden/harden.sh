#!/bin/bash
# SHIM: Aegis Hardening Command

function aegis_harden() {
    source "$MODULES_DIR/harden/engine.sh"
    run_hardening_engine
}
