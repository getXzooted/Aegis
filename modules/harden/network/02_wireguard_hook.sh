#!/bin/bash
# NETWORK 02: Optional future hook for remote queueing over WireGuard only

if [[ "${AEGIS_NETWORK_WIREGUARD_ALLOW:-false}" == "true" ]]; then
    local iface="${AEGIS_NETWORK_WIREGUARD_IFACE:-wg0}"
    local port="${AEGIS_RUNTIME_BIND_PORT:-8080}"
    iptables -A INPUT -i "$iface" -p tcp --dport "$port" -j ACCEPT
    log_success "Allowed TCP/$port exclusively over $iface."
else
    log_info "WireGuard remote hook disabled (loopback only)."
fi
