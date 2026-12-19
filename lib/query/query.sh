#!/bin/bash
set -euo pipefail

API_URL="${API_URL:-http://127.0.0.1:8080/v1/chat/completions}"

PROMPT="${*:-}"
if [[ ! -t 0 ]]; then
    STDIN_DATA="$(cat)"
    PROMPT="${PROMPT:+$PROMPT$'\n\n'}$STDIN_DATA"
fi

if [[ -z "$PROMPT" ]]; then
    echo "Usage: aegis query \"<prompt>\" (or pipe via stdin)"
    exit 1
fi

python3 - "$API_URL" "$PROMPT" <<'PYEOF'
import json, sys, urllib.request

api_url, prompt = sys.argv[1], sys.argv[2]
payload = json.dumps({
    "model": "aegis-cli",
    "messages": [
        {"role": "system", "content": "You are Aegis, a concise offline Linux and security assistant."},
        {"role": "user", "content": prompt}
    ],
    "max_tokens": 768,
    "temperature": 0.3,
    "cache_prompt": False
}).encode("utf-8")

req = urllib.request.Request(
    api_url,
    data=payload,
    headers={"Content-Type": "application/json"},
    method="POST"
)
with urllib.request.urlopen(req, timeout=300) as resp:
    data = json.loads(resp.read().decode("utf-8"))
print(data.get("choices", [{}])[0].get("message", {}).get("content", "").strip())
PYEOF