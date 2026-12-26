#!/bin/bash
# LIB: Aegis Help Command (aegis help)

function aegis_help() {
    cat <<EOF
Aegis — Hardened, Air-Gapped Local AI Inference Appliance

Usage:
  aegis <command> [options]

Commands:
  install [model]     Run single-pass install (prep, scan, build, test, harden, verify)
  prep                Prepare unprivileged user, ZRAM, and THP
  runtime             Compile llama.cpp offline (-DLLAMA_CURL=OFF) and deploy service
  harden              Apply kernel, filesystem, and fail-closed iptables lockdown
  verify              Run network, process, and memory audit scorecards
  status              Display service state, firewall, models, temp, RAM, and ZRAM
  desktop             Launch interactive TUI workstation console
  query "<prompt>"    Send a local prompt to llama-server
  feed <file> "<prompt>"   Analyze a file or piped stdin with a prompt
  policies --list                       List available prompt-policy YAML files
  policies --start <name> [--target f]  Run a prompt-policy audit against a file or stdin
  benchmark [runs]    Run deterministic tok/s, latency, and thermal drift sweep
  echo [chapters]     Generate offline Echo story chapters, images, and TTS audio
                        --tune          Benchmark safe max_tokens & thermal limits
                        --no-images     Skip Stable Diffusion chapter artwork
                        --no-tts        Skip audio narration rendering
                        --install-sd    Install stable-diffusion.cpp & sd_turbo
                        --install-tts   Install Piper TTS voice engine
  scan <file> [opts]  Verify and promote a model into read-only storage (0440)
                        --pin           Pin SHA-256 into manifest.sha256
                        --sha256 <hex>  Verify against an explicit SHA-256 hash
                        --allow-pickle  Permit .pt/.pth/.bin/.pkl inspection
                        --move          Move file instead of copying (default: copy)
  model list          List model YAML profiles in config/ and install status
  model use <profile> Switch active aegis.yml to a model profile and restart
  update              Safely open DNS/HTTPS, update Aegis, smoke test, and re-lock
  help                Show this help message

Examples:
  sudo aegis install /path/to/OLMo-2-1124-7B-Instruct-Q4_K_M.gguf
  sudo aegis scan /tmp/model.gguf --pin
  sudo aegis query "Explain iptables default DROP policies in two sentences."
  sudo aegis feed --plain /etc/iptables/rules.v4 "Audit for open ports."
  sudo aegis policies --list
  sudo aegis policies --start iptables_lockdown
  ss -tulpn | sudo aegis policies --start open_ports
  sudo aegis benchmark 5
  sudo aegis verify
EOF
}