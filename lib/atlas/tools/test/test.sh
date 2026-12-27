#!/usr/bin/env bash
atlas_tool_test() {
    aegis atlas tools
    aegis atlas add policy iptables_lockdown
    aegis atlas add query "Answer in one sentence: what is the loopback IP address?"
    aegis atlas status
    aegis atlas run-once
    aegis atlas status
    aegis atlas list
    aegis atlas show latest
}