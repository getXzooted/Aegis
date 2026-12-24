#!/bin/bash
# NETWORK 02: Optional future hook for remote queueing over WireGuard only

if [[ "${AEGIS_NETWORK_WIREGUARD_ALLOW:-false}" == "true" ]]; then
    iptables -A INPUT -i "$AEGIS_NETWORK_WIREGUARD_IFACE" -p tcp --dport "$AEGIS_RUNTIME_BIND_PORT" -j ACCEPT
    log_success "Allowed TCP/$AEGIS_RUNTIME_BIND_PORT exclusively over $AEGIS_NETWORK_WIREGUARD_IFACE."
else
    log_info "WireGuard remote hook disabled (loopback only)."
fi