#!/bin/bash
# CORE: YAML-to-Env Config Engine (yq v4 Properties Mode)

function load_config() {
    local yq_bin="/usr/local/bin/yq"
    [[ -x "$yq_bin" ]] || { log_warning "yq not installed yet; skipping config load"; return 0; }

    for cfg in "$CONFIG_DIR/aegis.yml" "$CONFIG_DIR/hardening.yml"; do
        [[ -f "$cfg" ]] || continue
        local flat_cfg
        flat_cfg=$("$yq_bin" e '.' -o=props "$cfg" 2>/dev/null) || continue

        while IFS='=' read -r key value; do
            [[ -z "$key" || "$key" =~ ^# ]] && continue
            local clean_key
            clean_key="$(echo "$key" | tr '.' '_' | xargs)"
            local var_name="AEGIS_${clean_key^^}"
            value="$(echo "$value" | tr -d '\r' | xargs)"
            value="${value%\"}"; value="${value#\"}"
            value="${value%\'}"; value="${value#\'}"
            export "$var_name"="$value"
        done <<< "$flat_cfg"
    done
}
