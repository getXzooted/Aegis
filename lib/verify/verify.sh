#!/bin/bash
# SHIM: Aegis Verification Audit Command

function aegis_verify() {
    run_phase "Security Audit" "$MODULES_DIR/verify"
}
