# Aegis — Hardened Local AI Sandbox (Raspberry Pi 5, 8GB)

Modular, engine-driven Infrastructure-as-Code (IaC) deployment for a strictly offline, auditable local LLM sandbox on Raspberry Pi 5 (64-bit Lite / aarch64).

## Architecture
- **Inference:** Source-compiled `llama.cpp` built with `-DLLAMA_CURL=OFF` (no HTTP client capability in binary) and ARM64 Cortex-A76 optimizations.
- **Isolation:** Unprivileged, login-disabled `aegis` user, read-only model storage, strict systemd sandboxing, and fail-closed `iptables` policies.
- **Execution Engine:** Thin `lib/` CLI shims dispatching to categorized `modules/` phase loops driven by `core/runner.sh` and declarative YAML in `config/aegis.yml`.

## Quick Install (Pi 5)
```bash
curl -sSL https://raw.githubusercontent.com/getXrooted/aegis/main/install.sh | sudo bash
```

## Lifecycle
```bash
sudo aegis install   # Prep OS, unprivileged user, ZRAM, build deps
sudo aegis runtime   # Compile llama.cpp offline and deploy systemd unit
# Copy your .gguf model into /opt/aegis/models/ and set filename in /opt/aegis/config/aegis.yml
sudo aegis harden    # Apply sysctl, fail-closed iptables, and filesystem lockdown
sudo aegis verify    # Audit ports, firewall policy, process user, and memory
sudo aegis status    # Inspect service health and memory headroom
```
