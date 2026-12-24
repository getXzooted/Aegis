# Security Policy

## Reporting a Vulnerability

If you discover a security issue in Aegis—such as a firewall bypass, systemd sandbox escape, model-scanning flaw, or privilege escalation—please report it responsibly:

1. **Do not** open a public GitHub issue containing exploit details or proof-of-concept payloads.
2. Submit a private report via GitHub Security Advisories on `getxzooted/aegis` (or contact the maintainer directly if advisories are unavailable).
3. Include in your report:
   * Aegis commit hash or version
   * Output of `sudo aegis verify` (redact sensitive hostnames if needed)
   * Minimal reproduction steps and expected vs. actual behavior

## Security Design Principles

* **Fail-Closed Networking:** `INPUT`, `FORWARD`, and `OUTPUT` default to `DROP` on both IPv4 and IPv6. Rules are persisted via `netfilter-persistent`.
* **No Runtime Egress:** `llama.cpp` is compiled from source with `-DLLAMA_CURL=OFF`.
* **Loopback-Only Binding:** `llama-server` binds strictly to `127.0.0.1` (`runtime.bind_host`) unless an operator explicitly enables the WireGuard hook (`network.wireguard_allow: true`).
* **Least Privilege:** `llama-server` executes under the unprivileged `aegis` user inside a hardened systemd unit (`NoNewPrivileges=true`, `ProtectSystem=strict`, `PrivateTmp=true`, `MemoryDenyWriteExecute=true`).
* **Supply-Chain Integrity:** Models must pass `aegis scan` (extension allowlist, optional static scanning, and SHA-256 verification) before promotion to read-only storage (`0440`, `root:aegis`). Hashes can be pinned in `manifest.sha256` with `--pin`.
* **Fail-Safe Updates:** `sudo aegis update` opens only DNS/HTTPS egress while keeping `INPUT` at `DROP`, leaves `models/` and `runtime/` untouched, runs a 60-second inference smoke test, and uses a `RETURN` trap to re-apply `aegis harden` on exit.

## Verification

After any installation, update, or configuration change, verify the appliance posture with:

```bash
sudo aegis verify
```

All checks in `01_network_audit.sh`, `02_process_audit.sh`, and `03_memory_audit.sh` should pass before treating the node as locked down.