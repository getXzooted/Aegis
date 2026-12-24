#!/bin/bash
# PREP 03: Enable madvise Transparent Hugepages for ARM64 inference

THP_PATH="/sys/kernel/mm/transparent_hugepage/enabled"

if [[ -w "$THP_PATH" ]]; then
    if grep -q '\[madvise\]' "$THP_PATH"; then
        log_info "Transparent Hugepages already set to madvise."
    else
        echo madvise > "$THP_PATH"
        log_success "Transparent Hugepages set to madvise."
    fi
else
    log_warning "THP sysfs path not writable; skipping."
fi