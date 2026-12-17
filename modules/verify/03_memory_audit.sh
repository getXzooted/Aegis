#!/bin/bash
# VERIFY 03: Inspect RAM headroom and ZRAM state

free -h
swapon --show || log_info "No active swap devices."
