# Aegis

Required Notice: Copyright 2026 Josh Logan (https://github.com/getxzooted)

Hardened, air-gapped local LLM inference appliance for Raspberry Pi (ARM64).

Aegis compiles `llama.cpp` from source with network support disabled (`-DLLAMA_CURL=OFF`), runs inference under an unprivileged systemd sandbox bound strictly to `127.0.0.1`, locks model weights read-only (`0440`), and enforces default-`DROP` firewall policies on `INPUT`, `FORWARD`, and `OUTPUT` (IPv4 and IPv6).

## Quick Start

### 1. Bootstrap Aegis
```bash
curl -sSL https://raw.githubusercontent.com/getxzooted/aegis/main/install.sh | sudo bash
```

### 2. Full Setup
Change into the directory holding your staged `.gguf` file (for example, a USB drive) and run:
```bash
sudo aegis install
```
Or pass a model path explicitly:
```bash
sudo aegis install /path/to/model.gguf
```

`aegis install` runs OS prep (`aegis install`), scans and pins the model (`aegis scan --pin`), compiles `llama.cpp` and deploys the service (`aegis runtime`), waits for `/health`, executes a 60-second inference smoke test, locks down the host (`aegis harden`), and verifies the node (`aegis verify`).

## CLI Commands

| Command | Description |
| :--- | :--- |
| `sudo aegis install [file]` | End-to-end install: prep, scan/pin, build, smoke test, harden, and verify |
| `sudo aegis install` | Create the `aegis` service user, configure ZRAM, and tune Transparent Huge Pages |
| `sudo aegis runtime` | Build `llama.cpp` offline (`-DLLAMA_CURL=OFF`) and deploy `aegis-llm.service` |
| `sudo aegis scan <file> [opts]` | Inspect and promote a model to read-only storage (`0440`, `root:aegis`) |
| `sudo aegis harden` | Apply kernel sysctls, lock files/models, enforce `DROP` policies, verify unit |
| `sudo aegis verify` | Run pass/fail audits on firewall rules, loopback bind, permissions, and memory |
| `aegis status` | Print `SERVICE \| FW \| MODELS \| TEMP \| RAM \| ZRAM` summary bar + unit status |
| `aegis query "<prompt>"` | Send a prompt directly to the local `llama-server` endpoint |
| `aegis benchmark` | Run token-generation speed and thermal sweep |
| `aegis desktop` | Launch the `whiptail` TUI workstation console |
| `sudo aegis update` | Temporarily allow DNS/HTTPS, sync Aegis code, smoke test, and re-lock |
| `aegis help` | Show CLI usage |

### `aegis scan` Options
* `--pin` — Write or update the model's SHA-256 hash in `/opt/aegis/models/manifest.sha256` (`0440`, `root:aegis`).
* `--sha256 <hash>` — Verify the model against an explicit SHA-256 hash before promotion.
* `--allow-pickle` — Permit inspection of `.pt`, `.pth`, `.bin`, or `.pkl` files (requires `modelscan` or `picklescan`).

## Configuration

All paths and runtime parameters are centralized—modules do not carry inline defaults:

* **`env.sh`** — Core directory layout (`AEGIS_ROOT`, `CONFIG_DIR`, `CORE_DIR`, `LIB_DIR`, `MODULES_DIR`, `AEGIS_LOG_DIR`, `AEGIS_LOG_FILE`, `AEGIS_REPO`).
* **`config/aegis.yml`** — System user, paths, ZRAM percent, `llama.cpp` build and runtime flags, loopback bind host/port, and network lockdown toggles.
* **`config/hardening.yml`** — Toggles for model permission locking, fail-closed firewall enforcement, IPv6 disable, and systemd sandbox verification.

## Operational Notes

* **Firewall:** `modules/harden/network/` flushes `filter`, `nat`, and `mangle`, permits loopback and `ESTABLISHED,RELATED`, and sets `INPUT`, `FORWARD`, and `OUTPUT` to `DROP`. Rules persist via `netfilter-persistent`.
* **Updates:** `sudo aegis update` leaves `models/` and `runtime/` untouched and wraps execution in a `RETURN` trap that unconditionally calls `aegis harden` on exit.
* **Logs:** System activity is logged to `$AEGIS_LOG_FILE` and model scan results to `$AEGIS_LOG_DIR/scan_audit.log`.

## License

PolyForm Noncommercial 1.0.0 — see LICENSE