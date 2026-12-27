#!/usr/bin/env bash
atlas_tool_test() {
    aegis atlas tools

    # 1. Force periodic_audit to fire on the next run-once
    rm -f /var/lib/aegis/atlas/.last_open_ports

    # 2. Seed manual jobs alongside what triggers will enqueue
    aegis atlas add policy iptables_lockdown
    aegis atlas add query "Answer in one sentence: what is the loopback IP address?"

    aegis atlas status
    # Triggers fire first (periodic_audit -> open_ports, config_watch -> baseline hash),
    # then queue drains and any policy fail chains depth=1 follow-ups
    aegis atlas run-once
    aegis atlas status
    aegis atlas list
    aegis atlas show latest
}