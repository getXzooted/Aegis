#!/bin/bash
# SHIM: Aegis Help Command

function aegis_help() {
    cat <<EOF
Aegis Hardened Local AI Sandbox CLI
Usage: sudo aegis <command>

Commands:
  install    Run OS prep (aegis user, ZRAM, THP, build deps)
  runtime    Compile llama.cpp (-DLLAMA_CURL=OFF) & deploy systemd unit
  harden     Apply kernel, fail-closed iptables, and filesystem lockdown
  verify     Run pass/fail audit of network, process, model perms, and memory
  scan       Vet & promote model files from quarantine (aegis scan <file>)
  query      Send a direct prompt to local llama-server
  echo       Run Echo story/image/TTS pipeline (aegis echo [chapters])
  desktop    Launch TUI workstation menu
  update     Temporarily open egress, pull repo update, re-harden
  benchmark  Run deterministic inference benchmark (aegis benchmark [runs])
  status     Show service status and RAM headroom
  help       Show this help menu
EOF
}
