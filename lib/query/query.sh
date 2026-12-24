#!/bin/bash
# LIB: Aegis Local Query Command (aegis query)

function aegis_query() {
    local prompt="$*"

    if [[ -z "$prompt" ]]; then
        log_error "Usage: aegis query \"<prompt>\""
        return 1
    fi

    local endpoint="http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/completion"
    local payload response

    payload="$(jq -n \
        --arg prompt "$prompt" \
        '{prompt: $prompt, n_predict: 256, temperature: 0.7}')"

    response="$(curl -sf -X POST "$endpoint" \
        -H "Content-Type: application/json" \
        -d "$payload")" || {
            log_error "Failed to reach llama-server at $endpoint"
            return 1
        }

    echo "$response" | jq -r '.content // empty'
}