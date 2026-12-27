#!/bin/bash
# LIB: Aegis Model Profile Switcher (aegis model [list|use <profile.yml>])

ACTION="${1:-list}"
PROFILE="${2:-}"
YQ_BIN="$(command -v yq 2>/dev/null || echo "/usr/local/bin/yq")"

case "$ACTION" in
    list)
        log_step "Available model profiles in $CONFIG_DIR:"
        for f in "$CONFIG_DIR"/*.yml; do
            [[ -f "$f" ]] || continue
            base="$(basename "$f")"
            [[ "$base" == "hardening.yml" || "$base" == "aegis.yml" ]] && continue
            mfile="$("$YQ_BIN" e '.runtime.model_file // ""' "$f" 2>/dev/null || true)"
            [[ -z "$mfile" ]] && continue
            if [[ -f "$AEGIS_SYSTEM_MODELS_DIR/$mfile" ]]; then
                log_success "  $base -> $mfile (installed)"
            else
                log_warning "  $base -> $mfile (missing in $AEGIS_SYSTEM_MODELS_DIR)"
            fi
        done
        ;;
    use)
        if [[ -z "$PROFILE" ]]; then
            log_error "Usage: sudo aegis model use <profile.yml>"
            exit 1
        fi
        [[ "$PROFILE" != *.yml ]] && PROFILE="${PROFILE}.yml"

        if [[ "$PROFILE" == "aegis.yml" ]]; then
            log_error "aegis.yml is the active config, not a selectable profile. Use e.g. olmo-2-7b.yml or olmo-2-1b.yml."
            exit 1
        fi

        SRC_YML="$CONFIG_DIR/$PROFILE"
        if [[ ! -f "$SRC_YML" ]]; then
            log_error "Profile not found: $SRC_YML"
            exit 1
        fi

        TARGET_MODEL="$("$YQ_BIN" e '.runtime.model_file // ""' "$SRC_YML" 2>/dev/null || true)"
        if [[ -z "$TARGET_MODEL" || ! -f "$AEGIS_SYSTEM_MODELS_DIR/$TARGET_MODEL" ]]; then
            log_error "Model file missing in $AEGIS_SYSTEM_MODELS_DIR: ${TARGET_MODEL:-<unset>}"
            exit 1
        fi

        cp "$SRC_YML" "$CONFIG_DIR/aegis.yml"
        chmod 0640 "$CONFIG_DIR/aegis.yml"
        log_success "Active config updated from $PROFILE"

        load_config
        source "$MODULES_DIR/runtime/02_deploy_service.sh"

        HEALTH_URL="http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/health"
        log_info "Waiting for $HEALTH_URL..."
        for i in $(seq 1 30); do
            if curl -sf "$HEALTH_URL" >/dev/null 2>&1; then
                log_success "Switched to $TARGET_MODEL and service is healthy."
                exit 0
            fi
            sleep 2
        done
        log_error "Service restarted, but health check timed out."
        exit 1
        ;;
    *)
        log_error "Usage: sudo aegis model [list | use <profile.yml>]"
        exit 1
        ;;
esac