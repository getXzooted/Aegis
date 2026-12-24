#!/bin/bash
# SERVICE 01: Verify systemd sandbox directives on aegis-llm.service

[[ "${AEGIS_HARDENING_VERIFY_SYSTEMD_SANDBOX:-true}" == "true" ]] || return 0

local unit="/etc/systemd/system/aegis-llm.service"
[[ -f "$unit" ]] || { log_warning "Unit not deployed yet; skipping."; return 0; }

for flag in "NoNewPrivileges=true" "ProtectSystem=strict" "PrivateTmp=true" "MemoryDenyWriteExecute=true"; do
    grep -q "^${flag}$" "$unit" || { log_error "Missing sandbox flag: $flag"; return 1; }
done

log_success "Systemd sandbox directives verified."