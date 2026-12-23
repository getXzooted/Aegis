#!/bin/bash
# LIB: Aegis Model Supply-Chain Gate (aegis scan)

function aegis_scan() {
    local TARGET=""
    local ALLOW_PICKLE=0
    local EXPECTED_HASH=""
    local QUARANTINE_DIR="${AEGIS_SYSTEM_QUARANTINE_DIR:-/opt/aegis/quarantine}"
    local MODELS_DIR="${AEGIS_SYSTEM_MODELS_DIR:-/opt/aegis/models}"
    local AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
    local MANIFEST="$MODELS_DIR/manifest.sha256"
    local AUDIT_LOG="/var/log/aegis/scan_audit.log"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --allow-pickle)
                ALLOW_PICKLE=1
                shift
                ;;
            --sha256)
                EXPECTED_HASH="${2:-}"
                shift 2
                ;;
            -h|--help)
                echo "Usage: sudo aegis scan <model_file> [--allow-pickle] [--sha256 <hash>]"
                return 0
                ;;
            *)
                TARGET="$1"
                shift
                ;;
        esac
    done

    if [[ -z "$TARGET" || ! -f "$TARGET" ]]; then
        log_error "Model file not found: ${TARGET:-<none>}"
        return 1
    fi

    mkdir -p "$QUARANTINE_DIR" "$MODELS_DIR" "$(dirname "$AUDIT_LOG")"

    local BASENAME EXT ACTUAL_HASH
    BASENAME="$(basename "$TARGET")"
    EXT="${BASENAME##*.}"
    EXT="${EXT,,}"

    log_step "Aegis Model Scan: $BASENAME"

    # 1. Extension allowlist gate
    case "$EXT" in
        gguf|safetensors)
            log_info "Format .$EXT allowed by default."
            ;;
        pt|pth|bin|pkl)
            if [[ "$ALLOW_PICKLE" -ne 1 ]]; then
                log_error "Rejected pickle-based format '.$EXT'. Re-run with --allow-pickle to inspect anyway."
                return 1
            fi
            log_warning "Pickle format '.$EXT' permitted via --allow-pickle override."
            ;;
        *)
            log_error "Blocked unrecognized model extension: .$EXT"
            return 1
            ;;
    esac

    # 2. SHA-256 pinning check
    ACTUAL_HASH="$(sha256sum "$TARGET" | awk '{print $1}')"
    log_info "SHA-256: $ACTUAL_HASH"

    if [[ -z "$EXPECTED_HASH" && -f "$MANIFEST" ]]; then
        EXPECTED_HASH="$(grep -E "[[:space:]]${BASENAME}$" "$MANIFEST" | awk '{print $1}' | tail -n 1 || true)"
    fi

    if [[ -n "$EXPECTED_HASH" ]]; then
        if [[ "${ACTUAL_HASH,,}" != "${EXPECTED_HASH,,}" ]]; then
            log_error "SHA-256 mismatch! Expected: $EXPECTED_HASH | Got: $ACTUAL_HASH"
            return 1
        fi
        log_success "SHA-256 matches pinned hash."
    else
        log_warning "No pinned SHA-256 provided or found in $MANIFEST."
    fi

    # 3. Static format scan
    case "$EXT" in
        gguf)
            if command -v gguf-radar >/dev/null 2>&1; then
                log_info "Running gguf-radar static scan..."
                gguf-radar scan "$TARGET" || { log_error "gguf-radar flagged $BASENAME"; return 1; }
                log_success "gguf-radar passed."
            else
                log_warning "gguf-radar not installed; skipping GGUF header/template scan."
            fi
            ;;
        pt|pth|bin|pkl)
            if command -v modelscan >/dev/null 2>&1; then
                log_info "Running modelscan..."
                modelscan -p "$TARGET" || { log_error "modelscan flagged $BASENAME"; return 1; }
                log_success "modelscan passed."
            elif command -v picklescan >/dev/null 2>&1; then
                log_info "Running picklescan..."
                picklescan -p "$TARGET" || { log_error "picklescan flagged $BASENAME"; return 1; }
                log_success "picklescan passed."
            else
                log_error "No pickle scanner installed (modelscan or picklescan). Refusing to promote."
                return 1
            fi
            ;;
    esac

    # 4. Promote read-only into /opt/aegis/models/
    local DEST="$MODELS_DIR/$BASENAME"
    if [[ "$(readlink -f "$TARGET")" != "$(readlink -f "$DEST" 2>/dev/null || echo "")" ]]; then
        mv "$TARGET" "$DEST"
    fi
    chown root:"$AI_USER" "$DEST"
    chmod 0440 "$DEST"

    printf "%s  %s  %s  PASS\n" "$(date -Is)" "$ACTUAL_HASH" "$BASENAME" >> "$AUDIT_LOG"
    log_success "Promoted $BASENAME -> $DEST (0440, root:$AI_USER)"
}