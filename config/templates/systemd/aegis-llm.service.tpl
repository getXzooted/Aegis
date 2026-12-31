[Unit]
Description=Aegis Hardened Local LLM Service (__MODEL_FILE__)
After=network.target

[Service]
Type=simple
User=__USER__
Group=__USER__
ExecStart=__RUNTIME_DIR__/bin/llama-server \
  -m __MODELS_DIR__/__MODEL_FILE__ \
  --host __BIND_HOST__ \
  --port __BIND_PORT__ \
  -t __THREADS__ \
  -c __CTX_SIZE__ \
  -ctk __KV_CACHE__ \
  -ctv __KV_CACHE__ \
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