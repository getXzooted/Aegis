#!/bin/bash
# NETWORK 03: Enforce fail-closed DROP policy when offline lockdown is enabled

if [[ "${AEGIS_NETWORK_OFFLINE_LOCKDOWN:-true}" == "true" && "${AEGIS_HARDENING_FIREWALL_FAIL_CLOSED:-true}" == "true" ]]; then
    iptables -P INPUT DROP
    iptables -P FORWARD DROP
    iptables -P OUTPUT DROP
    netfilter-persistent save >/dev/null 2>&1 || true
    log_success "Fail-closed offline firewall policy active (INPUT/FORWARD/OUTPUT = DROP)."
else
    log_warning "Offline lockdown disabled in config; leaving default policies untouched."
fi
