# Aegis Threat Model

This document defines the assets Aegis protects, the threat scenarios it addresses, the concrete controls enforced on the host, and the explicit boundaries of what remains out of scope.

## Protected Assets

* **Inference Data:** Local prompts, completions, and in-memory KV cache context processed by `llama-server`.
* **Model Weights:** Verified model artifacts stored under `$AEGIS_SYSTEM_MODELS_DIR` and pinned hashes in `manifest.sha256`. * **Runtime Binaries:** Locally compiled `llama-server` and `llama-cli` under `$AEGIS_SYSTEM_RUNTIME_DIR/bin`.
* **Host OS Integrity:** The Raspberry Pi appliance running Aegis, its firewall state, and its systemd service configuration.

## Threat Scenarios & Mitigations

| Threat Scenario | Control / Mitigation | Verification |
| :--- | :--- | :--- |
| **Silent telemetry or data exfiltration from the inference runtime** | `llama.cpp` is compiled from source with `-DLLAMA_CURL=OFF`. `iptables` and `ip6tables` flush `filter`, `nat`, and `mangle` and enforce default `DROP` policies on `INPUT`, `FORWARD`, and `OUTPUT`. | `sudo aegis verify` runs `01_network_audit.sh` to assert `DROP` policies and confirm outbound HTTPS to `1.1.1.1` fails. |
| **Accidental LAN exposure of the HTTP inference API** | `llama-server` binds strictly to `runtime.bind_host` (`127.0.0.1`) on `runtime.bind_port` (`8080`). | `01_network_audit.sh` checks `ss -tlnp` and fails if `llama-server` or port `8080` is listening beyond loopback. |
| **Malicious or tampered model weights entering storage** | `aegis scan` enforces an extension allowlist (`.gguf` and `.safetensors` allowed by default; pickle formats require `--allow-pickle`), verifies SHA-256 against `--sha256` or `manifest.sha256`, and runs static scanners (`gguf-radar`, `modelscan`, or `picklescan`) when present. | Logged to `$AEGIS_LOG_DIR/scan_audit.log` with timestamp, SHA-256, filename, and `PASS` status. |
| **Runtime modification or poisoning of model files** | Promoted model files and `manifest.sha256` are owned by `root:aegis` with mode `0440` (read-only to the service user). `$AEGIS_ROOT` is write-protected (`chmod -R go-w`). \vert{} `02_process_audit.sh` fails if any model file in `$AEGIS_SYSTEM_MODELS_DIR` is not `0440`. |
| **Privilege escalation or arbitrary code execution via `llama-server`** | Runs as the unprivileged `aegis` user inside a hardened systemd unit (`NoNewPrivileges=true`, `ProtectSystem=strict`, `PrivateTmp=true`, `MemoryDenyWriteExecute=true`). | `01_verify_unit.sh` checks all four directives on `/etc/systemd/system/aegis-llm.service`; `02_process_audit.sh` verifies process ownership. |
| **Interrupted update leaving outbound firewall open** | `lib/update/update.sh` registers a `RETURN` trap that removes the temporary clone directory and invokes `aegis harden` on any exit path. | `aegis update` runs `aegis harden` and `aegis verify` after the 60-second inference smoke test. |

## Out of Scope / Explicit Assumptions

* **Physical Access:** An attacker with physical access to the microSD card, USB drive, or serial console can bypass OS-level controls. Full-disk encryption is not managed by Aegis.
* **Host Kernel Compromise:** Aegis relies on the Linux kernel to enforce `iptables`/`ip6tables`, `sysctl` hardening, filesystem permissions, and systemd sandboxing.
* **Supply-Chain Compromise During Bootstrap / Update:** `install.sh` and `aegis update` pull code from `getxzooted/aegis` over HTTPS and compile `llama.cpp` from upstream. Operators should inspect commits before running updates.
* **Remote Access:** Disabled by default. Enabling `network.wireguard_allow: true` in `config/aegis.yml` opens `runtime.bind_port` exclusively on `network.wireguard_iface` and places peer key management on the operator.