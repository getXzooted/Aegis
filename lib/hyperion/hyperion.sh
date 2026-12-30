#!/usr/bin/env bash
# LIB: Hyperion Integration Commands (aegis hyperion [allow])
set -euo pipefail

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

    log_success "Allowed TCP/22 (SSH) exclusively from ${sender_ip}."
}