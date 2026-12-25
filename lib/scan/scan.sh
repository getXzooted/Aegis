#!/bin/bash
# LIB: Aegis Model Supply-Chain Gate (aegis scan)

function aegis_scan() {
    local target=""
    local allow_pickle=0
    local pin_hash=0
    local expected_hash=""
    local move_mode=0
    local quarantine_dir="$AEGIS_ROOT/quarantine"
    local manifest="$AEGIS_SYSTEM_MODELS_DIR/manifest.sha256"
    local audit_log="$AEGIS_LOG_DIR/scan_audit.log"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --allow-pickle)
                allow_pickle=1
                shift
                ;;
            --pin)
                pin_hash=1
                shift
                ;;
            --sha256)
                expected_hash="${2:-}"
                shift 2
                ;;
            --move)
                move_mode=1
                shift
                ;;
            -h|--help)
                echo "Usage: sudo aegis scan <model_file> [--allow-pickle] [--pin] [--sha256 <hash>]"
                return 0
                ;;
            *)
                target="$1"
                shift
                ;;
        esac
    done

    if [[ -z "$target" || ! -f "$target" ]]; then
        log_error "Model file not found: ${target:-<none>}"
        return 1
    fi

    mkdir -p "$quarantine_dir" "$AEGIS_SYSTEM_MODELS_DIR" "$AEGIS_LOG_DIR"

    local basename ext actual_hash
    basename="$(basename "$target")"
    ext="${basename##*.}"
    ext="${ext,,}"

    log_step "Aegis Model Scan: $basename"

    # 1. Extension allowlist gate
    case "$ext" in
        gguf|safetensors)
            log_info "Format .$ext allowed by default."
            ;;
        pt|pth|bin|pkl)
            if [[ "$allow_pickle" -ne 1 ]]; then
                log_error "Rejected pickle-based format '.$ext'. Re-run with --allow-pickle to inspect anyway."
                return 1
            fi
            log_warning "Pickle format '.$ext' permitted via --allow-pickle override."
            ;;
        *)
            log_error "Blocked unrecognized model extension: .$ext"
            return 1
            ;;
    esac

    # 2. SHA-256 pinning check
    actual_hash="$(sha256sum "$target" | awk '{print $1}')"
    log_info "SHA-256: $actual_hash"

    if [[ -z "$expected_hash" && -f "$manifest" ]]; then
        expected_hash="$(grep -E "[[:space:]]${basename}$" "$manifest" | awk '{print $1}' | tail -n 1 || true)"
    fi

    if [[ -n "$expected_hash" ]]; then
        if [[ "${actual_hash,,}" != "${expected_hash,,}" ]]; then
            log_error "SHA-256 mismatch! Expected: $expected_hash | Got: $actual_hash"
            return 1
        fi
        log_success "SHA-256 matches pinned hash."
    else
        log_warning "No pinned SHA-256 provided or found in $manifest."
    fi

    # 3. Static format scan
    case "$ext" in
        gguf)
            if command -v gguf-radar >/dev/null 2>&1; then
                log_info "Running gguf-radar static scan..."
                gguf-radar scan "$target" || { log_error "gguf-radar flagged $basename"; return 1; }
                log_success "gguf-radar passed."
            else
                log_warning "gguf-radar not installed; skipping GGUF header/template scan."
            fi
            ;;
        pt|pth|bin|pkl)
            if command -v modelscan >/dev/null 2>&1; then
                log_info "Running modelscan..."
                modelscan -p "$target" || { log_error "modelscan flagged $basename"; return 1; }
                log_success "modelscan passed."
            elif command -v picklescan >/dev/null 2>&1; then
                log_info "Running picklescan..."
                picklescan -p "$target" || { log_error "picklescan flagged $basename"; return 1; }
                log_success "picklescan passed."
            else
                log_error "No pickle scanner installed (modelscan or picklescan). Refusing to promote."
                return 1
            fi
            ;;
    esac

    # 4. Promote read-only into models directory
    local dest="$AEGIS_SYSTEM_MODELS_DIR/$basename"
    if [[ "$(readlink -f "$target")" != "$(readlink -f "$dest" 2>/dev/null || echo "")" ]]; then
        if [[ "$move_mode" -eq 1 ]]; then
            mv "$target" "$dest"
        else
            cp "$target" "$dest"
        fi
    fi
    chown root:"$AEGIS_SYSTEM_USER" "$dest"
    chmod 0440 "$dest"

    # 5. Optional --pin into manifest.sha256
    if [[ "$pin_hash" -eq 1 ]]; then
        touch "$manifest"
        grep -vE "[[:space:]]${basename}$" "$manifest" > "${manifest}.tmp" 2>/dev/null || true
        printf "%s  %s\n" "$actual_hash" "$basename" >> "${manifest}.tmp"
        mv "${manifest}.tmp" "$manifest"
        chown root:"$AEGIS_SYSTEM_USER" "$manifest"
        chmod 0440 "$manifest"
        log_success "Pinned SHA-256 for $basename in $manifest."
    fi

    printf "%s  %s  %s  PASS\n" "$(date -Is)" "$actual_hash" "$basename" >> "$audit_log"
    log_success "Promoted $basename -> $dest (0440, root:$AEGIS_SYSTEM_USER)"
}