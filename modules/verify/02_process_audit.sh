#!/bin/bash
# VERIFY 02: Confirm inference process runs as unprivileged aegis user

AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
if pgrep -u "$AI_USER" -x llama-server >/dev/null 2>&1; then
    log_success "llama-server is running under unprivileged user: $AI_USER"
else
    log_warning "llama-server process not active under $AI_USER."
fi
