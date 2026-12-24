#!/bin/bash
# PREP 01: Create dedicated unprivileged, login-disabled aegis user & dirs

AI_USER="${AEGIS_SYSTEM_USER:-aegis}"
MODELS_DIR="${AEGIS_SYSTEM_MODELS_DIR:-$AEGIS_ROOT/models}"
RUNTIME_DIR="${AEGIS_SYSTEM_RUNTIME_DIR:-$AEGIS_ROOT/runtime}"

if ! id "$AI_USER" >/dev/null 2>&1; then
    useradd --system --no-create-home --shell /usr/sbin/nologin "$AI_USER"
    log_success "Created unprivileged system user: $AI_USER"
else
    log_info "User $AI_USER already exists."
fi

mkdir -p "$MODELS_DIR" "$RUNTIME_DIR/bin"
chown -R root:"$AI_USER" "$MODELS_DIR" "$RUNTIME_DIR"
chmod 0750 "$MODELS_DIR" "$RUNTIME_DIR"
log_success "Prepared $MODELS_DIR and $RUNTIME_DIR (0750, root:$AI_USER)."