mkdir -p config/templates/systemd

cat <<'EOF' > config/templates/systemd/aegis-atlas.service.tpl
[Unit]
Description=Aegis Atlas Autonomous Security Audit Engine
After=network.target aegis-llm.service
Wants=aegis-llm.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/aegis
ExecStart=/usr/bin/env bash /opt/aegis/bin/aegis atlas start
Restart=always
RestartSec=5
Nice=10
MemoryMax=256M
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF