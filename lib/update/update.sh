#!/bin/bash
# LIB: Aegis Safe Online Update Command (aegis update [tag | --experimental|-e])

function aegis_update() {
    if [[ $EUID -ne 0 ]]; then
        log_error "Run with: sudo aegis update [tag | --experimental|-e]"
        return 1
    fi

    local target_ref=""
    local experimental=0

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -e|--experimental)
                experimental=1
                shift
                ;;
            -h|--help)
                cat <<'EOF'
Usage:
  sudo aegis update                Update to latest release tag
  sudo aegis update <tag>          Update/pin to a specific release tag (e.g. Aegis_v1.0.0)
  sudo aegis update -e|--experimental  Pull bleeding-edge main branch
EOF
                return 0
                ;;
            *)
                target_ref="$1"
                shift
                ;;
        esac
    done

    local tmp_dir hardened health_url test_reply
    tmp_dir="$(mktemp -d /tmp/aegis-update.XXXXXX)"
    hardened=0
    health_url="http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/health"

    cleanup_and_harden() {
        rm -rf "$tmp_dir"
        if [[ "$hardened" -eq 0 ]]; then
            log_warning "Re-applying offline lockdown via exit trap..."
            aegis harden || log_error "aegis harden returned non-zero; inspect iptables!"
        fi
    }
    trap cleanup_and_harden RETURN

    log_step "Opening minimal outbound egress (DNS + HTTPS only; INPUT stays DROP)"
    iptables -I INPUT 1 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    iptables -I OUTPUT 1 -p udp --dport 53 -j ACCEPT
    iptables -I OUTPUT 1 -p tcp --dport 53 -j ACCEPT
    iptables -I OUTPUT 1 -p tcp --dport 443 -j ACCEPT

    if [[ "$experimental" -eq 1 ]]; then
        log_info "Cloning experimental main branch from $AEGIS_REPO..."
        git clone --depth 1 --branch main "$AEGIS_REPO" "$tmp_dir"
    elif [[ -n "$target_ref" ]]; then
        log_info "Cloning specific release '$target_ref' from $AEGIS_REPO..."
        git clone --depth 1 --branch "$target_ref" "$AEGIS_REPO" "$tmp_dir"
    else
        log_info "Fetching latest release tag from $AEGIS_REPO..."
        local latest_tag
        latest_tag="$(git ls-remote --tags --refs --sort='v:refname' "$AEGIS_REPO" \
            | awk -F/ '{print $NF}' | tail -n 1)"
        if [[ -z "$latest_tag" ]]; then
            log_error "No release tags found at $AEGIS_REPO (use --experimental to pull main)."
            return 1
        fi
        log_info "Cloning latest release tag '$latest_tag'..."
        git clone --depth 1 --branch "$latest_tag" "$AEGIS_REPO" "$tmp_dir"
    fi

local cfg_file="$AEGIS_ROOT/config/aegis.yml"
    local yq_bin saved_h_allow="" saved_h_ip="" saved_admin=""
    yq_bin="$(command -v yq 2>/dev/null || echo "/usr/local/bin/yq")"

    if [[ -f "$cfg_file" && -x "$yq_bin" ]]; then
        saved_h_allow="$("$yq_bin" e -r '.network.hyperion_allow // ""' "$cfg_file" 2>/dev/null || true)"
        saved_h_ip="$("$yq_bin" e -r '.network.hyperion_ip // ""' "$cfg_file" 2>/dev/null || true)"
        saved_admin="$("$yq_bin" e -r '.network.administer // ""' "$cfg_file" 2>/dev/null || true)"
    fi

    log_info "Syncing code files to $AEGIS_ROOT (models/ and runtime/ untouched)..."
    local item
    for item in bin config core lib modules policies env.sh; do
        if [[ -e "$tmp_dir/$item" ]]; then
            rm -rf "$AEGIS_ROOT/$item"
            cp -r "$tmp_dir/$item" "$AEGIS_ROOT/"
        fi
    done

    if [[ -f "$cfg_file" && -x "$yq_bin" ]]; then
        if [[ "$saved_h_allow" == "true" && -n "$saved_h_ip" && "$saved_h_ip" != REPLACE_* ]]; then
            "$yq_bin" e -i ".network.hyperion_allow = true | .network.hyperion_ip = \"${saved_h_ip}\"" "$cfg_file"
            log_success "Preserved Hyperion allow rule (${saved_h_ip}) in $cfg_file"
        fi
        if [[ -n "$saved_admin" && "$saved_admin" != "null" ]]; then
            "$yq_bin" e -i ".network.administer = \"${saved_admin}\"" "$cfg_file"
        fi
        chmod 0640 "$cfg_file"
    fi
    chmod +x "$AEGIS_ROOT/bin/aegis"
    find "$AEGIS_ROOT" -type f -name "*.sh" -exec chmod +x {} +
    ln -sf "$AEGIS_ROOT/bin/aegis" /usr/local/bin/aegis

    local llm_model="$AEGIS_SYSTEM_MODELS_DIR/$AEGIS_RUNTIME_MODEL_FILE"
    if [[ -f "$llm_model" ]]; then
        chown root:"$AEGIS_SYSTEM_USER" "$llm_model"
        chmod 0440 "$llm_model"
        log_success "Model preserved and locked: $llm_model"
    else
        log_warning "Configured model not found at $llm_model"
    fi

    log_info "Restarting aegis-llm.service..."
    systemctl restart aegis-llm.service

    log_info "Waiting for health check at $health_url..."
    local i healthy=0
    for i in $(seq 1 30); do
        if curl -sf "$health_url" >/dev/null 2>&1; then
            healthy=1
            log_success "Server is healthy."
            break
        fi
        sleep 2
    done

    if [[ "$healthy" -eq 0 ]]; then
        log_error "Health check timed out."
        return 1
    fi

    log_info "Running timed inference smoke test (60s timeout)..."
    test_reply="$(timeout 60 bash -c 'aegis query "Reply with the single word: OK"' 2>/dev/null || true)"
    if [[ -z "${test_reply//[[:space:]]/}" ]]; then
        log_error "Smoke test failed or timed out."
        return 1
    fi
    log_success "Smoke test passed: $test_reply"

    log_step "Re-applying offline lockdown"
    aegis harden
    hardened=1

    log_step "Verifying locked-down node"
    aegis verify

    log_success "Aegis update complete and locked down."
}