#!/bin/bash
# SHIM: Aegis Runtime Build & Deploy Command

function aegis_runtime() {
    run_phase "AI Runtime" "$MODULES_DIR/runtime"
}
