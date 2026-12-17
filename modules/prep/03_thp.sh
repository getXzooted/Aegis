#!/bin/bash
# PREP 03: Enable madvise Transparent Hugepages for ARM64 inference

if [[ -w /sys/kernel/mm/transparent_hugepage/enabled ]]; then
    echo madvise > /sys/kernel/mm/transparent_hugepage/enabled
    log_success "Transparent Hugepages set to madvise."
else
    log_warning "THP sysfs path not writable; skipping."
fi
