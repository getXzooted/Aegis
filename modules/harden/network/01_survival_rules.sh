#!/bin/bash
# NETWORK 01: Establish loopback & established-connection survival rules FIRST

for table in filter nat mangle; do
    iptables -t "$table" -F
    iptables -t "$table" -X
done

iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

if command -v ip6tables >/dev/null 2>&1; then
    ip6tables -F
    ip6tables -X
    ip6tables -A INPUT -i lo -j ACCEPT
    ip6tables -A OUTPUT -o lo -j ACCEPT
fi

log_success "Loopback and established survival rules loaded (IPv4 + IPv6)."