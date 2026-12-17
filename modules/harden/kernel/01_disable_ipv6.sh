#!/bin/bash
# KERNEL 01: Disable IPv6 stack completely

[[ "${AEGIS_HARDENING_DISABLE_IPV6:-true}" == "true" ]] || return 0

cat <<EOF > /etc/sysctl.d/90-aegis-ipv6.conf
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
net.ipv6.conf.lo.disable_ipv6 = 1
EOF

sysctl --system >/dev/null
log_success "IPv6 disabled."
