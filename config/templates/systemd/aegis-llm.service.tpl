[Unit]
Description=Aegis Hardened Local LLM Policy Service (Phi-3.5-mini)
After=network.target

[Service]
Type=simple
User=aegis
Group=aegis
ExecStart=/opt/aegis/runtime/bin/llama-server \
  -m /opt/aegis/models/Phi-3.5-mini-instruct-Q4_K_M.gguf \
  --host 127.0.0.1 \
  --port 8081 \
  -t 4 \
  -c 4096 \
  -ctk q8_0 \
  -ctv q8_0 \
  --no-webui
Restart=on-failure
RestartSec=5

# Strict Systemd Sandbox Boundaries
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictRealtime=true
RestrictSUIDSGID=true
LockPersonality=true
MemoryDenyWriteExecute=true
RestrictAddressFamilies=AF_INET
ReadOnlyPaths=__MODELS_DIR__ __RUNTIME_DIR__
CapabilityBoundingSet=
AmbientCapabilities=

[Install]
WantedBy=multi-user.target
