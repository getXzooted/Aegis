#!/bin/bash
# RUNTIME 02: Render hardened systemd unit from template

TPL="$TEMPLATES_DIR/systemd/aegis-llm.service.tpl"
UNIT="/etc/systemd/system/aegis-llm.service"

[[ -f "$TPL" ]] || { log_error "Missing template: $TPL"; return 1; }

sed \
    -e "s|__USER__|${AEGIS_SYSTEM_USER:-aegis}|g" \
    -e "s|__RUNTIME_DIR__|${AEGIS_SYSTEM_RUNTIME_DIR:-/opt/aegis/runtime}|g" \
    -e "s|__MODELS_DIR__|${AEGIS_SYSTEM_MODELS_DIR:-/opt/aegis/models}|g" \
    -e "s|__MODEL_FILE__|${AEGIS_RUNTIME_MODEL_FILE}|g" \
    -e "s|__BIND_HOST__|${AEGIS_RUNTIME_BIND_HOST:-127.0.0.1}|g" \
    -e "s|__BIND_PORT__|${AEGIS_RUNTIME_BIND_PORT:-8080}|g" \
    -e "s|__THREADS__|${AEGIS_RUNTIME_THREADS:-4}|g" \
    -e "s|__CTX_SIZE__|${AEGIS_RUNTIME_CTX_SIZE:-4096}|g" \
    -e "s|__KV_CACHE__|${AEGIS_RUNTIME_KV_CACHE_TYPE:-q8_0}|g" \
    "$TPL" > "$UNIT"

chmod 0644 "$UNIT"
systemctl daemon-reload
systemctl enable aegis-llm.service

if [[ -f "${AEGIS_SYSTEM_MODELS_DIR}/${AEGIS_RUNTIME_MODEL_FILE}" ]]; then
    systemctl restart aegis-llm.service
    log_success "aegis-llm.service started."
else
    log_warning "Service enabled, but model not yet in ${AEGIS_SYSTEM_MODELS_DIR}/${AEGIS_RUNTIME_MODEL_FILE}."
fi
