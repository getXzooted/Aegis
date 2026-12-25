#!/bin/bash
# LIB: Aegis Help Command (aegis help)

function aegis_help() {
    cat <<EOF
Aegis — Hardened, Air-Gapped Local AI Inference Appliance

Usage:
  aegis <command> [options]

Commands:
  install             Run full install and build llama.cpp offline
  prep                Prepare unprivileged user, ZRAM, and THP
  harden              Apply kernel, filesystem, and fail-closed iptables lockdown
  verify              Run network, process, and memory audit scorecards
  status              Display service state, firewall, models, temp, RAM, and ZRAM
  query "<prompt>"    Send a local prompt to llama-server
  scan <file> [opts]  Verify and promote a model into read-only storage
                        --pin           Pin SHA-256 into manifest.sha256
                        --sha256 <hex>  Verify against an explicit SHA-256 hash
                        --allow-pickle  Permit .pt/.pth/.bin/.pkl inspection
  model list          List model YAML profiles in config/ and install status
  model use <profile> Switch active aegis.yml to a model profile and restart
  update              Safely open DNS/HTTPS, update Aegis, smoke test, and re-lock
  help                Show this help message
EOF
}