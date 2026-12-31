#!/usr/bin/env bash
# LIB: Hyperion Integration Commands (aegis hyperion [allow])

aegis_hyperion() {
    local subcmd="${1:-help}"
    shift || true

    case "$subcmd" in
        allow)
            _hyperion_allow "$@"
            ;;
        *)
            cat <<'EOF'
Usage: aegis hyperion <command>

Commands:
  allow [ip]    Authorize a Hyperion sender IP in config/aegis.yml and allow TCP/22 in iptables
EOF
            ;;
    esac
}

_hyperion_allow() {
    local cfg="$CONFIG_DIR/aegis.yml"
    local yq_bin
    yq_bin="$(command -v yq 2>/dev/null || echo "/usr/local/bin/yq")"

    local sender_ip="${1:-$("$yq_bin" e '.network.hyperion_ip // ""' "$cfg" 2>/dev/null || true)}"

    if [[ -z "$sender_ip" || "$sender_ip" == "null" || "$sender_ip" == "auto" || "$sender_ip" == REPLACE_* || "$sender_ip" == *X ]]; then
        read -r -p "Enter Hyperion sender IP: " sender_ip
    fi

    # Basic IPv4 sanity check so iptables never chokes on typos or placeholders
    if ! [[ "$sender_ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        log_error "Invalid IPv4 address: '${sender_ip}'"
        return 1
    fi

    "$yq_bin" e -i ".network.hyperion_allow = true | .network.hyperion_ip = \"${sender_ip}\"" "$cfg"
    chmod 0640 "$cfg"
    log_success "Updated $cfg (hyperion_allow=true, hyperion_ip=${sender_ip})"

    load_config
    iptables -C INPUT -p tcp -s "$sender_ip" --dport 22 -j ACCEPT 2>/dev/null \
        || iptables -A INPUT -p tcp -s "$sender_ip" --dport 22 -j ACCEPT

    if command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save >/dev/null 2>&1 || log_warning "netfilter-persistent save returned non-zero."
    fi

    # 1. Ensure aegis-drop exists with /bin/bash and a locked password (no password login)
    if ! id aegis-drop >/dev/null 2>&1; then
        useradd -m -s /bin/bash aegis-drop
    else
        usermod -s /bin/bash aegis-drop
    fi
    passwd -l aegis-drop >/dev/null 2>&1 || true

   # 2. Ensure aegis-drop exists with /bin/bash and a locked password (no password login)
    if ! id aegis-drop >/dev/null 2>&1; then
        useradd -m -s /bin/bash aegis-drop
    else
        usermod -s /bin/bash aegis-drop
    fi
    passwd -l aegis-drop >/dev/null 2>&1 || true

    mkdir -p /var/lib/aegis/staging/hyperion
    chown aegis-drop:aegis-drop /var/lib/aegis/staging/hyperion
    chmod 0750 /var/lib/aegis/staging/hyperion

    # 3. Auto-bootstrap: if aegis-drop has no key yet, temporarily allow admin SSH
    if [[ ! -s /home/aegis-drop/.ssh/authorized_keys ]]; then
        "$yq_bin" e -i '.network.administer = "ssh"' "$cfg"
        log_info "No authorized_keys for aegis-drop yet; temporarily set network.administer=ssh"
    fi

    # 4. Read administer mode from config/aegis.yml (defaults to locally if unset)
    local admin_mode
    admin_mode="$("$yq_bin" e -r '.network.administer // "locally"' "$cfg" 2>/dev/null || echo "locally")"

    # 5. Write hardened sshd drop-in for aegis-drop (+ AllowUsers if locally)
    mkdir -p /etc/ssh/sshd_config.d
    {
        if [[ "$admin_mode" == "locally" ]]; then
            echo "AllowUsers aegis-drop"
            echo ""
        fi
        cat <<'SSHEOF'
Match User aegis-drop
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    AllowTcpForwarding no
    AllowAgentForwarding no
    X11Forwarding no
    PermitTTY no
    ForceCommand /usr/local/bin/aegis-ingest-hyperion
SSHEOF
    } > /etc/ssh/sshd_config.d/aegis-drop.conf

    # 6. Validate sshd config before enabling/reloading SSH
    if sshd -t; then
        systemctl enable --now ssh
        systemctl reload ssh
        log_success "SSH configured and active (administer=${admin_mode})."
    else
        log_error "sshd -t failed! Check /etc/ssh/sshd_config.d/aegis-drop.conf"
        return 1
    fi
}