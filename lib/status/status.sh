#!/bin/bash
# SHIM: Aegis Status Command

function aegis_status() {
    log_step "Aegis Service Status"
    systemctl --no-pager -l status aegis-llm.service || true
    log_step "Memory & ZRAM"
    free -h
    swapon --show || true
}
