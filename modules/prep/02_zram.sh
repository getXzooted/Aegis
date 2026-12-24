#!/bin/bash
# PREP 02: Disable disk swap and configure lightweight ZRAM for OS pages

ZRAM_PCT="${AEGIS_SYSTEM_ZRAM_PERCENT:-25}"

if systemctl list-unit-files | grep -q '^dphys-swapfile\.service'; then
    systemctl disable --now dphys-swapfile.service 2>/dev/null || true
    log_info "Disabled disk-backed dphys-swapfile."
fi

cat <<EOF > /etc/default/zramswap
ALGO=lz4
PERCENT=${ZRAM_PCT}
PRIORITY=100
EOF

if systemctl list-unit-files | grep -q '^zramswap\.service'; then
    systemctl enable --now zramswap.service
    log_success "ZRAM configured (${ZRAM_PCT}% RAM, lz4)."
else
    log_warning "zramswap.service not found; install zram-tools to enable ZRAM."
fi