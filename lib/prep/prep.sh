#!/bin/bash
# SHIM: Aegis Install / Prep Command

function aegis_install() {
    run_phase "OS Prep" "$MODULES_DIR/prep"
}
