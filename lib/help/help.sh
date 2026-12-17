#!/bin/bash
# SHIM: Aegis Help Command

function aegis_help() {
    cat <<EOF
Aegis Hardened Local AI Sandbox CLI
Usage: sudo aegis <command>

Commands:
  install   Run OS prep (aegis user, ZRAM, THP, build deps)
  runtime   Compile llama.cpp (-DLLAMA_CURL=OFF) & deploy systemd unit
  harden    Apply kernel, fail-closed iptables, and filesystem lockdown
  verify    Run read-only audit of network, process, and memory state
  benchmark [runs]   Run deterministic inference benchmark (optional: repeat N times for stats)
  status    Show service status and RAM headroom
  help      Show this help menu
EOF
}
