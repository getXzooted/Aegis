#!/bin/bash
# LIB: Aegis Safe Online Update Command (aegis update)

function aegis_update() {
    if [[ $EUID -ne 0 ]]; then
        log_error "Run with: sudo aegis update"
        return 1
    fi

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

    log_info "Cloning latest Aegis repo from $AEGIS_REPO..."
    git clone --depth 1 "$AEGIS_REPO" "$tmp_dir"

    log_info "Syncing code files to $AEGIS_ROOT (models/ and runtime/ untouched)..."
    local item
    for item in bin config core lib modules env.sh; do
        if [[ -e "$tmp_dir/$item" ]]; then
            rm -rf "$AEGIS_ROOT/$item"
            cp -r "$tmp_dir/$item" "$AEGIS_ROOT/"
        fi
    done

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