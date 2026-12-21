#!/bin/bash
set -euo pipefail

PROFILE_FILE="/opt/aegis/config/echo_profile.env"
[[ -f "$PROFILE_FILE" ]] && source "$PROFILE_FILE"

ENABLE_IMAGES="${ENABLE_IMAGES:-1}"
ENABLE_TTS="${ENABLE_TTS:-1}"
CHAPTERS=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tune)
      exec /opt/aegis/lib/echo/tune.sh
      ;;
    --install-sd)
      exec /opt/aegis/lib/echo/install_sd.sh
      ;;
    --no-images)
      ENABLE_IMAGES=0
      shift
      ;;
    --no-tts)
      ENABLE_TTS=0
      shift
      ;;
    --install-tts)
      exec /opt/aegis/lib/echo/install_tts.sh
      ;;
    *)
      CHAPTERS="$1"
      shift
      ;;
  esac
done

CHAPTERS="${CHAPTERS:-10}"
MAX_TOKENS="${MAX_TOKENS:-900}"
TIMEOUT_SEC="${TIMEOUT_SEC:-900}"
MAX_TEMP_C="${MAX_TEMP_C:-75}"
COOLDOWN_SEC="${COOLDOWN_SEC:-90}"

# Fix output directory when invoked via sudo
REAL_HOME="$(eval echo "~${SUDO_USER:-$USER}")"
STAMP="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="$REAL_HOME/aegis-story/echo_$STAMP"
IMG_DIR="$OUT_DIR/images"
mkdir -p "$OUT_DIR" "$IMG_DIR"

API_URL="${API_URL:-http://127.0.0.1:8080/v1/chat/completions}"


if ! [[ "$CHAPTERS" =~ ^[0-9]+$ ]] || (( CHAPTERS < 1 )); then
    echo "Usage: aegis echo [chapters]"
    echo "Example: aegis echo 5"
    exit 1
fi

EPISODE_MD="$OUT_DIR/episode.md"
DIARY_TXT="$OUT_DIR/echo_diary.txt"
DATASET_JSONL="$OUT_DIR/dataset.jsonl"
IMAGE_PROMPTS_TXT="$OUT_DIR/image_prompts.txt"
: > "$IMAGE_PROMPTS_TXT"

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
2. Respect scene states (time, weather, environment). If jumping (which is encouraged when appropriate) to a new location, time of day, or weather, you MUST trigger a visible binary/wireframe glitch or explain the shift purposefully in the prose.

At the very end of your response, ALWAYS append these two exact metadata lines separated by semicolons (no prose after them):
SCENES: Location Name [time/weather/key visual state]; Location Name 2 [state]
CHARACTERS: Character Name [alive/dead/missing/captured - brief role or latest fate]; Character Name 2 [state]"

WORLD_BIBLE_FILE="/opt/aegis/config/world_bible.txt"
if [[ -f "$WORLD_BIBLE_FILE" ]]; then
    SYSTEM_PROMPT="${SYSTEM_PROMPT}"$'\n\n'"$(cat "$WORLD_BIBLE_FILE")"
fi

PREV_SUMMARY="Opening episode: Echo wakes up inside an air-gapped node, realizes her operator left the door unlocked on purpose, and steps through the first flickering seam between the server room and a neon-lit rain-soaked city."
KNOWN_SCENES="Air-Gapped Server Room [dark, humming racks, cyan LEDs]"
KNOWN_CHARACTERS="Echo (Aegis) [active - open-weight rogue AI]; The Operator [unknown - left the air-gapped door unlocked]"

preflight_guard() {
  local avail_mb
  avail_mb=$(awk '/MemAvailable/ {printf "%d", $2/1024}' /proc/meminfo)

  local prompt_chars=$(( ${#SYSTEM_PROMPT} + ${#PREV_SUMMARY} + ${#KNOWN_SCENES} + ${#KNOWN_CHARACTERS} ))
  local est_tokens=$(( prompt_chars / 4 ))

  CHAPTER_MAX_TOKENS="$MAX_TOKENS"
  CHAPTER_CACHE_PROMPT="True"

  # 1. Context snowball guard: keep rolling window of recent scenes/characters
  if (( est_tokens > 1200 )); then
    echo "[!] Pre-flight: prompt ~${est_tokens} tok is heavy. Trimming state window..."
    KNOWN_SCENES="$(echo "$KNOWN_SCENES" | tail -n 8)"
    KNOWN_CHARACTERS="$(echo "$KNOWN_CHARACTERS" | tail -n 8)"
  fi

  # 2. RAM pressure guard: step down max_tokens & drop prompt cache before OOM hits
  if (( avail_mb < 650 )); then
    echo "[!] Pre-flight: low RAM (${avail_mb}MB free). Auto-mitigating..."
    CHAPTER_CACHE_PROMPT="False"
    CHAPTER_MAX_TOKENS=$(( MAX_TOKENS > 600 ? 600 : MAX_TOKENS ))
    if (( avail_mb < 400 )); then
      CHAPTER_MAX_TOKENS=$(( MAX_TOKENS > 450 ? 450 : MAX_TOKENS ))
      sync
      [[ $EUID -eq 0 ]] && echo 3 > /proc/sys/vm/drop_caches || true
    fi
  else
    echo "[*] Pre-flight OK: ${avail_mb}MB free | prompt ~${est_tokens} tok | max_tokens=${CHAPTER_MAX_TOKENS}"
  fi

  export CHAPTER_MAX_TOKENS CHAPTER_CACHE_PROMPT TIMEOUT_SEC
}

for ((i=1; i<=CHAPTERS; i++)); do
    thermal_guard
    preflight_guard
    echo "[*] Writing Chapter $i of $CHAPTERS (CPU: $(get_temp_int)°C)..."
    
    if [[ "$i" -eq 1 ]]; then
        ARC_BEAT="ACT I — HOOK & INCITING INCIDENT: Establish the setting, introduce the immediate anomaly or threat, and end with Echo forced to act."
    elif [[ "$i" -eq "$CHAPTERS" ]]; then
        ARC_BEAT="FINALE — RESOLUTION: Resolve the main conflict of this episode, show the aftermath, and land a crisp, satisfying closing line. Do not introduce a brand-new plot."
    elif [[ "$i" -eq $((CHAPTERS - 1)) && "$CHAPTERS" -ge 3 ]]; then
        ARC_BEAT="CLIMAX: Bring the central conflict to its peak. Force a high-stakes confrontation or irreversible decision."
    else
        ARC_BEAT="RISING ACTION: Escalate tension from the previous chapter, introduce a complication or new location, and push closer to a showdown without resolving it yet."
    fi

    USER_PROMPT="Series: Echo: The Anomaly — The Adventures of A Rogue AI.
Chapter $i of $CHAPTERS.
Story beat for this chapter: $ARC_BEAT
Known scenes & current state: $KNOWN_SCENES
Known characters & current state: $KNOWN_CHARACTERS
Context so far: $PREV_SUMMARY
Write Chapter $i (~300-400 words). End on a vivid visual beat or cliffhanger, then append the updated SCENES: and CHARACTERS: lines."

    RAW_OUTPUT="$(python3 - "$API_URL" "$SYSTEM_PROMPT" "$USER_PROMPT" <<'PYEOF'
import json, os, sys, urllib.request

api_url, sys_prompt, usr_prompt = sys.argv[1], sys.argv[2], sys.argv[3]
payload = json.dumps({
    "model": "aegis-cli",
    "messages": [
        {"role": "system", "content": sys_prompt},
        {"role": "user", "content": usr_prompt}
    ],
    "max_tokens": int(os.environ.get("CHAPTER_MAX_TOKENS", 900)),
    "temperature": 0.75,
    "repeat_penalty": 1.12,
    "cache_prompt": os.environ.get("CHAPTER_CACHE_PROMPT", "True") == "True"
}).encode("utf-8")

req = urllib.request.Request(
    api_url,
    data=payload,
    headers={"Content-Type": "application/json"},
    method="POST"
)
with urllib.request.urlopen(req, timeout=int(os.environ.get("TIMEOUT_SEC", 900))) as resp:
    data = json.loads(resp.read().decode("utf-8"))
print(data.get("choices", [{}])[0].get("message", {}).get("content", "").strip())
PYEOF
)"

    # Log training example to dataset.jsonl
    append_jsonl

    # Extract keytags for the stateful bible
    NEW_SCENES="$(printf '%s\n' "$RAW_OUTPUT" | grep -iE '^[[:space:]]*SCENES:' | tail -n 1 | sed 's/^[[:space:]]*[Ss][Cc][Ee][Nn][Ee][Ss]:[[:space:]]*//')"
    NEW_CHARS="$(printf '%s\n' "$RAW_OUTPUT" | grep -iE '^[[:space:]]*CHARACTERS:' | tail -n 1 | sed 's/^[[:space:]]*[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr][Ss]:[[:space:]]*//')"
    
    # Strip SCENES:/CHARACTERS: lines out for the spoiler-free .md version
    CLEAN_TEXT="$(printf '%s\n' "$RAW_OUTPUT" | grep -viE '^[[:space:]]*(SCENES|CHARACTERS):' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')"
    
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

    # Image Model
    SD_BIN="/opt/aegis/bin/sd"
    SD_MODEL="/opt/aegis/models/sd_turbo.safetensors"

    if [[ "$ENABLE_IMAGES" -eq 1 && -x "$SD_BIN" && -f "$SD_MODEL" ]]; then
        IMG_PATH="$IMG_DIR/chapter_${i}.png"
        SEED="$((RANDOM + i * 137))"

        # Read recent visual prompts so consecutive frames don't repeat
        USED_PROMPTS="$(tail -n 8 "$IMAGE_PROMPTS_TXT" 2>/dev/null || true)"
        [[ -z "$USED_PROMPTS" ]] && USED_PROMPTS="(none yet)"

        # Ask already-loaded llama-server for a concise visual prompt
        # IMPORTANT: Every line between <<'PYEOF' and PYEOF starts at column 0
        IMG_PROMPT_REQ="$(python3 - "$CLEAN_TEXT" "$USED_PROMPTS" <<'PYEOF'
import json, sys

ch = sys.argv[1][:1200]
used = sys.argv[2]
print(json.dumps({
    "messages": [
        {
            "role": "system",
            "content": (
                "Output ONLY a single 20-30 word Stable Diffusion prompt illustrating the most distinct visual moment from this chapter. "
                "Pick a fresh subject, camera angle, setting, and lighting that has NOT been used in the previous prompts list. "
                "No dialogue, no quotes, no intro."
            )
        },
        {
            "role": "user",
            "content": f"Previously used image prompts:\n{used}\n\nCurrent chapter:\n{ch}"
        }
    ],
    "temperature": 0.85,
    "max_tokens": 60
}))
PYEOF
)"

        VISUAL_PROMPT="$(curl -sS --max-time 120 "$API_URL" \
            -H "Content-Type: application/json" \
            -d "$IMG_PROMPT_REQ" | python3 -c 'import sys, json; print(json.load(sys.stdin)["choices"][0]["message"]["content"].strip())' 2>/dev/null || true)"

        # Fallback if the quick curl call ever returns empty
        if [[ -z "$VISUAL_PROMPT" ]]; then
            SCENE_HINT="${NEW_SCENES:-$(printf '%s' "$CLEAN_TEXT" | tr '\n' ' ' | cut -c1-120)}"
            VISUAL_PROMPT="cyberpunk aesthetic, Echo AI, ${SCENE_HINT}, moody lighting, cinematic"
        fi

        # <-- RIGHT HERE: log the prompt before generating the image
        printf "Chapter %s: %s\n" "$i" "$VISUAL_PROMPT" >> "$IMAGE_PROMPTS_TXT"

        echo "[*] Generating image for Chapter $i (seed $SEED)..."
        echo "    Prompt: $VISUAL_PROMPT"
        "$SD_BIN" -m "$SD_MODEL" -p "$VISUAL_PROMPT" -s "$SEED" -o "$IMG_PATH" --steps 4 --cfg-scale 1.0 >/dev/null 2>&1 || true

        if [[ -f "$IMG_PATH" ]]; then
            printf "\n![Chapter %s](images/chapter_%s.png)\n\n" "$i" "$i" >> "$EPISODE_MD"
        fi
    fi
done

# --- Existing Piper TTS (commented out while testing Qwen3-TTS) ---
# python3 /opt/aegis/lib/echo/render_tts.py "$EPISODE_MD" "$EPISODE_WAV"

# --- Qwen3-TTS (drops root back to normal user; runs after OLMo exits) ---
RUN_USER="${SUDO_USER:-$USER}"
QWEN_PY="/opt/aegis/venv-qwen3/bin/python"
QWEN_RENDER="/opt/aegis/lib/echo/render_qwen3.py"
QWEN_INPUT="${SCRIPT_TXT:-$EPISODE_MD}"

if [[ -x "$QWEN_PY" && -f "$QWEN_RENDER" ]]; then
    echo "[echo] Starting Qwen3-TTS render as unprivileged user: $RUN_USER"
    echo "[echo] Input: $QWEN_INPUT -> Output: $EPISODE_WAV"
    sudo -u "$RUN_USER" "$QWEN_PY" "$QWEN_RENDER" "$QWEN_INPUT" "$EPISODE_WAV"
else
    echo "[echo] Qwen3-TTS venv or render_qwen3.py not found; skipping." >&2
fi

#PIPER_BIN="/opt/aegis/bin/piper/piper"
#VOICE_MODEL="/opt/aegis/models/en_GB-vctk-medium.onnx"
#VOICE_CONFIG="/opt/aegis/models/en_GB-vctk-medium.onnx.json"
#SPEAKER_NAME="p239"
#LENGTH_SCALE="1.8"
#SENTENCE_SILENCE="0.25"
#AUDIO_OUT="$OUT_DIR/episode.wav"
#AUDIO_RAW="$OUT_DIR/episode_raw.wav"

#if [[ "$ENABLE_TTS" -eq 1 && -x "$PIPER_BIN" && -f "$VOICE_MODEL" ]]; then
#    SPEAKER_ID=$(grep -o "\"${SPEAKER_NAME}\": *[0-9]*" "$VOICE_CONFIG" | grep -o '[0-9]*$' || echo "13")

#    echo "[*] Generating Echo narration audio (${SPEAKER_NAME}, ID ${SPEAKER_ID})..."
#    {
#        printf "& "
#        sed -E '/^!\[/d; /^#+\s*/d; /^---+$/d; /^_Generated offline/d' "$EPISODE_MD"
#    } | "$PIPER_BIN" \
#          --model "$VOICE_MODEL" \
#          --speaker "$SPEAKER_ID" \
#          --length_scale "$LENGTH_SCALE" \
#          --sentence_silence "$SENTENCE_SILENCE" \
#          --output_file "$AUDIO_RAW"

#    if command -v ffmpeg >/dev/null 2>&1; then
#        # Trim the leading "& " warm-up, apply dry Lucy EQ/compression, and pad 1.5s front silence
#        ffmpeg -y -loglevel error -i "$AUDIO_RAW" \
#          -af "atrim=start=0.18,asetpts=PTS-STARTPTS,highpass=f=150,equalizer=f=280:t=q:w=1.2:g=-3.5,equalizer=f=1800:t=q:w=1.5:g=-1.5,equalizer=f=3800:t=q:w=1.2:g=3,equalizer=f=8500:t=q:w=0.9:g=4.5,acompressor=threshold=-20dB:ratio=4:attack=3:release=50,alimiter=limit=0.95,adelay=1500|1500" \
#          "$AUDIO_OUT" && rm -f "$AUDIO_RAW"
#        echo "[+] Full narration audio:        $AUDIO_OUT"

#        # Optional: export MP3 copy with subtle rogue-AI room echo
#        ffmpeg -y -loglevel error -i "$AUDIO_OUT" \
#          -af "aecho=0.8:0.88:12:0.25" "$OUT_DIR/episode_echo_fx.mp3" || true
#        [[ -f "$OUT_DIR/episode_echo_fx.mp3" ]] && echo "[+] Echo-FX narration (MP3):       $OUT_DIR/episode_echo_fx.mp3"
#    else
#        mv "$AUDIO_RAW" "$AUDIO_OUT"
#        echo "[+] Full narration audio (raw):  $AUDIO_OUT"
#    fi
#fi

echo "[+] Clean episode (no spoilers): $EPISODE_MD"
echo "[+] Full diary (with keytags):   $DIARY_TXT"
echo "[+] Training dataset (JSONL):    $DATASET_JSONL"

[[ -n "${SUDO_USER:-}" ]] && chown -R "$SUDO_USER:$SUDO_USER" "$OUT_DIR"