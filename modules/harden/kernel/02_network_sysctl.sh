#!/bin/bash
# KERNEL 02: Hardened IPv4 network stack parameters

[[ "${AEGIS_HARDENING_NETWORK_SYSCTL:-true}" == "true" ]] || return 0

cat <<EOF > /etc/sysctl.d/91-aegis-net.conf
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_timestamps = 0
EOF

sysctl --system >/dev/null
log_success "Network sysctl hardening applied."
