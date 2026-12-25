#!/bin/bash
# SHIM: Aegis Install / Prep Command

function aegis_prep() {
    run_phase "OS Prep" "$MODULES_DIR/prep"
}
