# Aegis Architecture

Aegis follows a single-source-of-truth, modular execution design where `env.sh` defines core paths and `config/aegis.yml` supplies all runtime, system, and network parameters. Modules do not carry hardcoded inline defaults or variable assertions.

## Directory Layout

```text
/opt/aegis/
├── bin/aegis                 # Main CLI entrypoint (symlinked to /usr/local/bin/aegis)
├── env.sh                    # Core paths, logging paths, and upstream repo URL
├── config/
│   ├── aegis.yml             # System, runtime, network, and search configuration
│   └── hardening.yml         # Hardening enforcement toggles
├── core/                     # Config parser, logger, and module runner
├── lib/                      # User-facing CLI shims (desktop, help, query, scan, setup, status, update)
├── modules/
│   ├── system/               # OS prep: user, ZRAM, THP, CLI registration
│   ├── runtime/              # llama.cpp offline build and systemd unit deployment
│   ├── harden/               # Kernel sysctls, filesystem locks, iptables, unit verification
│   └── verify/               # Network, process, and memory pass/fail audits
├── models/                   # Read-only model storage (0440, root:aegis) + manifest.sha256
├── quarantine/               # Staging area for unverified model files
└── runtime/bin/              # Statically linked llama-server & llama-cli (0750, root:aegis)
```

## Execution Pipeline

1. **Bootstrap (`install.sh`)**: Installs dependencies, clones `getxzooted/aegis` into `/opt/aegis`, and symlinks `/usr/local/bin/aegis`.
2. **OS Prep (`modules/system/`)**: Creates the unprivileged `aegis` service user, configures ZRAM, and tunes Transparent Huge Pages.
3. **Model Gate (`lib/scan/scan.sh`)**: Validates file extensions (`.gguf` and `.safetensors` allowed by default; pickle formats require `--allow-pickle`), verifies SHA-256 against `--sha256` or `manifest.sha256`, runs static scanners when installed, promotes to `$AEGIS_SYSTEM_MODELS_DIR` at `0440`, and optionally pins hashes via `--pin`.
4. **Offline Runtime (`modules/runtime/`)**: Compiles `llama.cpp` with `-DLLAMA_CURL=OFF -DGGML_NATIVE=ON -DGGML_ARM_DOTPROD=ON -DGGML_LTO=ON -DBUILD_SHARED_LIBS=OFF` and deploys `aegis-llm.service` bound to `127.0.0.1:8080`.
5. **Lockdown (`modules/harden/`)**:
   * Locks `/opt/aegis` against non-root writes and sets model permissions to `0440` (`root:aegis`).
   * Flushes `filter`, `nat`, and `mangle` tables, permits loopback and `ESTABLISHED,RELATED`, and sets default `DROP` policies on IPv4 and IPv6.
   * Verifies mandatory systemd sandbox flags (`NoNewPrivileges=true`, `ProtectSystem=strict`, `PrivateTmp=true`, `MemoryDenyWriteExecute=true`).
6. **Verification (`modules/verify/`)**: Confirms `DROP` policies, verifies outbound HTTPS is blocked, checks `127.0.0.1`-only socket binding, confirms unprivileged execution, and audits `0440` model permissions.

## Update Flow (`lib/update/update.sh`)

`sudo aegis update` uses a fail-safe `RETURN` trap: it opens minimal outbound egress (UDP/TCP 53, TCP 443) while keeping `INPUT` at `DROP`, syncs only code directories (leaving `models/` and `runtime/` untouched), runs a health check and 60-second inference smoke test, and unconditionally re-runs `aegis harden` before exiting.