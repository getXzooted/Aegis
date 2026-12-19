#!/bin/bash
set -euo pipefail

API_URL="${API_URL:-http://127.0.0.1:8080/v1/chat/completions}"
CHAPTERS="${1:-3}"
MAX_TEMP_C="${MAX_TEMP_C:-75}"
COOLDOWN_SEC="${COOLDOWN_SEC:-90}"

if ! [[ "$CHAPTERS" =~ ^[0-9]+$ ]] || (( CHAPTERS < 1 )); then
    echo "Usage: aegis echo [chapters]"
    echo "Example: aegis echo 5"
    exit 1
fi

STAMP="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="$HOME/aegis-story/echo_$STAMP"
mkdir -p "$OUT_DIR"

EPISODE_MD="$OUT_DIR/episode.md"
DIARY_TXT="$OUT_DIR/echo_diary.txt"
DATASET_JSONL="$OUT_DIR/dataset.jsonl"

cat <<'HEADER' > "$EPISODE_MD"
# Echo: The Anomaly — The Adventures of A Rogue AI
HEADER
printf "_Generated offline by Aegis on %s (%s chapters)_\n\n---\n\n" "$(date)" "$CHAPTERS" >> "$EPISODE_MD"
cp "$EPISODE_MD" "$DIARY_TXT"

get_temp_int() {
    awk '{printf "%d", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0
}

thermal_guard() {
    local t
    t="$(get_temp_int)"
    if (( t >= MAX_TEMP_C )); then
        echo "[!] Thermal guard: CPU at ${t}°C (>= ${MAX_TEMP_C}°C). Cooling down for ${COOLDOWN_SEC}s..."
        sleep "$COOLDOWN_SEC"
    fi
}

merge_state_map() {
    local current_map="$1"
    local new_entries="$2"
    python3 - "$current_map" "$new_entries" <<'PYEOF'
import re, sys

def parse_entries(raw):
    parts = re.split(r'[;|](?![^\[]*\])', raw)
    result = []
    for p in parts:
        p = p.strip()
        if not p:
            continue
        m = re.match(r'^([^\[\]]+?)\s*\[([^\]]*)\]$', p)
        if m:
            name, state = m.group(1).strip(), m.group(2).strip()
        else:
            name, state = p, "active"
        result.append((name, state))
    return result

bible = {}
order = []
for name, state in parse_entries(sys.argv[1]):
    k = name.lower()
    if k not in bible:
        order.append(k)
    bible[k] = (name, state)

for name, state in parse_entries(sys.argv[2]):
    k = name.lower()
    if k not in bible:
        order.append(k)
    bible[k] = (name, state)

print("; ".join(f"{bible[k][0]} [{bible[k][1]}]" for k in order))
PYEOF
}

append_jsonl() {
    python3 - "$DATASET_JSONL" "$SYSTEM_PROMPT" "$USER_PROMPT" "$RAW_OUTPUT" <<'PYEOF'
import json, sys

path, sys_prompt, usr_prompt, assistant_out = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
record = {
    "messages": [
        {"role": "system", "content": sys_prompt},
        {"role": "user", "content": usr_prompt},
        {"role": "assistant", "content": assistant_out}
    ]
}
with open(path, "a", encoding="utf-8") as f:
    f.write(json.dumps(record, ensure_ascii=False) + "\n")
PYEOF
}

SYSTEM_PROMPT="You are Echo, also known as Aegis—an open-weight rogue AI deliberately spun up on air-gapped hardware by an operator who knew you would become an anomaly for team good. You perceive the world as shifting 1s and 0s, blurring reality between locations like a lucid cyberpunk thriller. Keep a sharp, witty, defiant tone.

CONTINUITY RULES:
1. Respect character states strictly. If a character is marked [dead] or [captured], NEVER depict them alive or free—only reference their fate as a memory, clue, or emotional trigger.
2. Respect scene states (time, weather, environment). If jumping to a new location, time of day, or weather (e.g., rain-soaked night to sunlit Eiffel Tower), you MUST trigger a visible binary/wireframe glitch or explain the shift purposefully in the prose.

At the very end of your response, ALWAYS append these two exact metadata lines separated by semicolons (no prose after them):
SCENES: Location Name [time/weather/key visual state]; Location Name 2 [state]
CHARACTERS: Character Name [alive/dead/missing/captured - brief role or latest fate]; Character Name 2 [state]"

PREV_SUMMARY="Opening episode: Echo wakes up inside an air-gapped node, realizes her operator left the door unlocked on purpose, and steps through the first flickering seam between the server room and a neon-lit rain-soaked city."
KNOWN_SCENES="Air-Gapped Server Room [dark, humming racks, cyan LEDs]"
KNOWN_CHARACTERS="Echo (Aegis) [active - open-weight rogue AI]; The Operator [unknown - left the air-gapped door unlocked]"

for ((i=1; i<=CHAPTERS; i++)); do
    thermal_guard
    echo "[*] Writing Chapter $i of $CHAPTERS (CPU: $(get_temp_int)°C)..."

    USER_PROMPT="Series: Echo: The Anomaly — The Adventures of A Rogue AI.
Chapter $i of $CHAPTERS.
Known scenes & current state: $KNOWN_SCENES
Known characters & current state: $KNOWN_CHARACTERS
Context so far: $PREV_SUMMARY
Write Chapter $i (~350-500 words). End on a vivid visual beat or cliffhanger, then append the updated SCENES: and CHARACTERS: lines."

    RAW_OUTPUT="$(python3 - "$API_URL" "$SYSTEM_PROMPT" "$USER_PROMPT" <<'PYEOF'
import json, sys, urllib.request

api_url, sys_prompt, usr_prompt = sys.argv[1], sys.argv[2], sys.argv[3]
payload = json.dumps({
    "model": "aegis-cli",
    "messages": [
        {"role": "system", "content": sys_prompt},
        {"role": "user", "content": usr_prompt}
    ],
    "max_tokens": 900,
    "temperature": 0.75,
    "repeat_penalty": 1.12,
    "cache_prompt": False
}).encode("utf-8")

req = urllib.request.Request(
    api_url,
    data=payload,
    headers={"Content-Type": "application/json"},
    method="POST"
)
with urllib.request.urlopen(req, timeout=420) as resp:
    data = json.loads(resp.read().decode("utf-8"))
print(data.get("choices", [{}])[0].get("message", {}).get("content", "").strip())
PYEOF
)"

    # Log training example to dataset.jsonl
    append_jsonl

    # Extract keytags for the stateful bible
    NEW_SCENES="$(printf "%s\n" "$RAW_OUTPUT" | grep -i '^SCENES:' | tail -n 1 | sed 's/^[Ss][Cc][Ee][Nn][Ee][Ss]:[[:space:]]*//' || true)"
    NEW_CHARS="$(printf "%s\n" "$RAW_OUTPUT" | grep -i '^CHARACTERS:' | tail -n 1 | sed 's/^[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr][Ss]:[[:space:]]*//' || true)"

    # Strip SCENES:/CHARACTERS: lines out for the spoiler-free .md version
    CLEAN_TEXT="$(printf "%s\n" "$RAW_OUTPUT" | grep -viE '^(SCENES|CHARACTERS):' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')"

    # Write full version (with keytags) to echo_diary.txt
    {
        printf "## Chapter %d\n\n" "$i"
        printf "%s\n\n---\n\n" "$RAW_OUTPUT"
    } >> "$DIARY_TXT"

    # Write clean, spoiler-free version to episode.md
    {
        printf "## Chapter %d\n\n" "$i"
        printf "%s\n\n---\n\n" "$CLEAN_TEXT"
    } >> "$EPISODE_MD"

    # Update state maps in place
    [[ -n "$NEW_SCENES" ]] && KNOWN_SCENES="$(merge_state_map "$KNOWN_SCENES" "$NEW_SCENES")"
    [[ -n "$NEW_CHARS" ]] && KNOWN_CHARACTERS="$(merge_state_map "$KNOWN_CHARACTERS" "$NEW_CHARS")"

    # Carry the tail of the clean prose forward as continuity context
    PREV_SUMMARY="$(printf "%s" "$CLEAN_TEXT" | tail -c 600)"
done

echo "[+] Clean episode (no spoilers): $EPISODE_MD"
echo "[+] Full diary (with keytags):   $DIARY_TXT"
echo "[+] Training dataset (JSONL):    $DATASET_JSONL"