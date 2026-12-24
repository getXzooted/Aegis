#!/bin/bash
# RUNTIME 02: Render hardened systemd unit from template

TPL="$TEMPLATES_DIR/systemd/aegis-llm.service.tpl"
UNIT="/etc/systemd/system/aegis-llm.service"
MODELS_DIR="${AEGIS_SYSTEM_MODELS_DIR:-$AEGIS_ROOT/models}"
RUNTIME_DIR="${AEGIS_SYSTEM_RUNTIME_DIR:-$AEGIS_ROOT/runtime}"
MODEL_FILE="${AEGIS_RUNTIME_MODEL_FILE:-}"

[[ -f "$TPL" ]] || { log_error "Missing template: $TPL"; return 1; }
if [[ -z "$MODEL_FILE" ]]; then
    log_error "AEGIS_RUNTIME_MODEL_FILE is unset in $CONFIG_DIR/aegis.yml"
    return 1
fi

sed \
    -e "s|__USER__|${AEGIS_SYSTEM_USER:-aegis}|g" \
    -e "s|__RUNTIME_DIR__|${RUNTIME_DIR}|g" \
    -e "s|__MODELS_DIR__|${MODELS_DIR}|g" \
    -e "s|__MODEL_FILE__|${MODEL_FILE}|g" \
    -e "s|__BIND_HOST__|${AEGIS_RUNTIME_BIND_HOST:-127.0.0.1}|g" \
    -e "s|__BIND_PORT__|${AEGIS_RUNTIME_BIND_PORT:-8080}|g" \
    -e "s|__THREADS__|${AEGIS_RUNTIME_THREADS:-4}|g" \
    -e "s|__CTX_SIZE__|${AEGIS_RUNTIME_CTX_SIZE:-4096}|g" \
    -e "s|__KV_CACHE__|${AEGIS_RUNTIME_KV_CACHE_TYPE:-q8_0}|g" \
    "$TPL" > "$UNIT"

chmod 0644 "$UNIT"
systemctl daemon-reload
systemctl enable aegis-llm.service

if [[ -f "$MODELS_DIR/$MODEL_FILE" ]]; then
    systemctl restart aegis-llm.service
    log_success "aegis-llm.service deployed and started."
else
    log_warning "Service enabled, but model not yet in $MODELS_DIR/$MODEL_FILE."
fi