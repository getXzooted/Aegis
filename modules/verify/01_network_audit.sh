#!/bin/bash
# VERIFY 01: Audit firewall policies and listening sockets

log_info "Checking iptables default policies..."
iptables -S | grep "^-P " || true

log_info "Checking listening TCP sockets..."
ss -tlnp | grep -E "llama-server|:${AEGIS_RUNTIME_BIND_PORT:-8080}" || log_warning "llama-server not currently listening."
