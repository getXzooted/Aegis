cat <<'EOF' > /opt/aegis/lib/echo/render_echo.sh
#!/usr/bin/env bash
set -euo pipefail

# --- Config ---
PIPER="/opt/aegis/bin/piper/piper"
MODEL="/opt/aegis/voices/en_GB-vctk-medium.onnx"
CONFIG="/opt/aegis/voices/en_GB-vctk-medium.onnx.json"
SPEAKER_NAME="p239"
LENGTH_SCALE="1.8"
SENTENCE_SILENCE="0.25"

# Lookup numeric ID for p239 (falls back to 13 for v1.0.0)
SPEAKER_ID=$(grep -o "\"${SPEAKER_NAME}\": *[0-9]*" "$CONFIG" | grep -o '[0-9]*$' || echo "13")

INPUT_TXT="${1:?Usage: $0 <input_story.txt> <output.wav>}"
OUT_WAV="${2:?Usage: $0 <input_story.txt> <output.wav>}"

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

RAW_WAV="$WORKDIR/echo_raw.wav"

# --- FFmpeg Chain: trim warm-up "& " + dry close-mic'd Lucy EQ + 1.5s adelay ---
AF_CHAIN="atrim=start=0.18,asetpts=PTS-STARTPTS,\
highpass=f=150,\
equalizer=f=280:t=q:w=1.2:g=-3.5,\
equalizer=f=1800:t=q:w=1.5:g=-1.5,\
equalizer=f=3800:t=q:w=1.2:g=3,\
equalizer=f=8500:t=q:w=0.9:g=4.5,\
acompressor=threshold=-20dB:ratio=4:attack=3:release=50,\
alimiter=limit=0.95,\
adelay=1500|1500"

# --- Render with leading "& " warm-up ---
{
  printf "& "
  cat "$INPUT_TXT"
} | "$PIPER" \
  --model "$MODEL" \
  --speaker "$SPEAKER_ID" \
  --length_scale "$LENGTH_SCALE" \
  --sentence_silence "$SENTENCE_SILENCE" \
  --output_file "$RAW_WAV"

# --- Process & export final episode.wav ---
ffmpeg -y -loglevel error \
  -i "$RAW_WAV" \
  -af "$AF_CHAIN" \
  "$OUT_WAV"

echo "Rendered Echo narration to: $OUT_WAV"
EOF
chmod +x /opt/aegis/lib/echo/render_echo.sh