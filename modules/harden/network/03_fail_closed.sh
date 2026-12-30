#!/bin/bash
# NETWORK 03: Enforce fail-closed DROP policy when offline lockdown is enabled

if [[ "${AEGIS_NETWORK_OFFLINE_LOCKDOWN:-true}" == "true" && "${AEGIS_HARDENING_FIREWALL_FAIL_CLOSED:-true}" == "true" ]]; then
    # Allow inbound SSH exclusively from the configured Hyperion sender (if valid IPv4)
    if [[ "${AEGIS_NETWORK_HYPERION_ALLOW:-false}" == "true" && "${AEGIS_NETWORK_HYPERION_IP:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        iptables -A INPUT -p tcp -s "${AEGIS_NETWORK_HYPERION_IP}" --dport 22 -j ACCEPT
        log_success "Allowed TCP/22 (SSH) exclusively from Hyperion (${AEGIS_NETWORK_HYPERION_IP})."
    fi

    iptables -P INPUT DROP
    iptables -P FORWARD DROP
    iptables -P OUTPUT DROP

    if command -v ip6tables >/dev/null 2>&1; then
        ip6tables -P INPUT DROP
        ip6tables -P FORWARD DROP
        ip6tables -P OUTPUT DROP
    fi

    if command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save >/dev/null 2>&1 || log_warning "netfilter-persistent save returned non-zero."
    fi

    log_success "Fail-closed offline firewall policy active (INPUT/FORWARD/OUTPUT = DROP)."
else
    log_warning "Offline lockdown disabled in config; leaving default policies untouched."
fi