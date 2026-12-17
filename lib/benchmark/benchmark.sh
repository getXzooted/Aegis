#!/bin/bash
# LIB: Aegis Benchmark Command

_bench_temp_c() {
    if [[ -r /sys/class/thermal/thermal_zone0/temp ]]; then
        awk '{printf "%.1f", $1/1000}' /sys/class/thermal/thermal_zone0/temp
    else
        echo "0.0"
    fi
}

_bench_ram_mb() {
    free -m | awk '/^Mem:/ {printf "%s/%sMB (avail: %sMB)", $3, $2, $7}'
}

_bench_zram_mb() {
    free -m | awk '/^Swap:/ {printf "%s/%sMB", $3, $2}'
}

aegis_benchmark() {
    local RUNS="${1:-${AEGIS_BENCH_RUNS:-1}}"
    if ! [[ "$RUNS" =~ ^[1-9][0-9]*$ ]]; then
        log_error "Run count must be a positive integer (got: '$RUNS')"
        return 1
    fi

    local URL="${AEGIS_API_URL:-http://127.0.0.1:8080/v1/chat/completions}"
    local HEALTH_URL="${URL%/v1/chat/completions}/health"
    local MAX_TOKENS="${AEGIS_BENCH_TOKENS:-200}"
    local LOG_DIR="${AEGIS_BENCH_LOG_DIR:-/var/log/aegis/benchmarks}"
    local PROMPT="Audit this Bash line for security flaws and provide a hardened fix in 4 sentences: eval \"iptables -A INPUT -s \$USER_IP -j ACCEPT\""

    echo "[*] Checking Aegis runtime health..."
    curl -sf "$HEALTH_URL" >/dev/null || { log_error "llama-server is not responding at $HEALTH_URL"; return 1; }

    local TMP_RESULTS
    TMP_RESULTS="$(mktemp /tmp/aegis-bench.XXXXXX.jsonl)"
    trap 'rm -f "${TMP_RESULTS:-}"' RETURN

    local TEMP_START RAM_BEFORE ZRAM_BEFORE PAYLOAD
    TEMP_START="$(_bench_temp_c)"
    RAM_BEFORE="$(_bench_ram_mb)"
    ZRAM_BEFORE="$(_bench_zram_mb)"

    PAYLOAD=$(python3 -c 'import json,sys; print(json.dumps({
      "model": "aegis-bench",
      "messages": [{"role": "user", "content": sys.argv[1]}],
      "max_tokens": int(sys.argv[2]),
      "temperature": 0.1,
      "cache_prompt": False
    }))' "$PROMPT" "$MAX_TOKENS")

    echo "[*] Running deterministic benchmark: ${RUNS} run(s) (max_tokens=${MAX_TOKENS}, temp=0.1, cache_prompt=false)..."

    local i T_START T_END RESP TEMP_NOW SUMMARY_LINE
    for ((i = 1; i <= RUNS; i++)); do
        T_START=$(date +%s.%N)
        RESP=$(curl -sS "$URL" -H "Content-Type: application/json" -d "$PAYLOAD")
        T_END=$(date +%s.%N)
        TEMP_NOW="$(_bench_temp_c)"

        SUMMARY_LINE=$(AEGIS_RESP="$RESP" python3 - "$i" "$RUNS" "$T_START" "$T_END" "$TEMP_NOW" "$TMP_RESULTS" <<'PYEOF'
import json, os, sys

idx, total, t_start, t_end, temp_c, out_path = sys.argv[1:7]
wall_s = float(t_end) - float(t_start)
data = json.loads(os.environ["AEGIS_RESP"])

timings = data.get("timings", {})
usage = data.get("usage", {})
model = data.get("model", "unknown")
reply = data.get("choices", [{}])[0].get("message", {}).get("content", "").strip()

p_tok = timings.get("prompt_n", usage.get("prompt_tokens", 0))
g_tok = timings.get("predicted_n", usage.get("completion_tokens", 0))
p_tps = float(timings.get("prompt_per_second", 0.0))
g_tps = float(timings.get("predicted_per_second", (g_tok / wall_s) if wall_s > 0 else 0.0))
ttft_ms = float(timings.get("prompt_ms", 0.0))

record = {
    "run": int(idx), "model": model, "p_tok": p_tok, "g_tok": g_tok,
    "p_tps": p_tps, "g_tps": g_tps, "ttft_ms": ttft_ms,
    "wall_s": wall_s, "temp_c": float(temp_c), "reply": reply,
}

with open(out_path, "a", encoding="utf-8") as f:
    f.write(json.dumps(record) + "\n")

if int(total) > 1:
    print(f"    [{idx}/{total}] Gen: {g_tps:6.2f} tok/s | Prompt: {p_tps:6.2f} tok/s | TTFT: {ttft_ms:6.0f} ms | Wall: {wall_s:5.2f}s | Temp: {float(temp_c):.1f}C")
PYEOF
)
        [[ -n "$SUMMARY_LINE" ]] && echo "$SUMMARY_LINE"
    done

    local TEMP_END RAM_AFTER ZRAM_AFTER REPORT OUT_FILE
    TEMP_END="$(_bench_temp_c)"
    RAM_AFTER="$(_bench_ram_mb)"
    ZRAM_AFTER="$(_bench_zram_mb)"

    REPORT=$(python3 - "$TMP_RESULTS" "$RUNS" "$TEMP_START" "$TEMP_END" "$RAM_BEFORE" "$RAM_AFTER" "$ZRAM_BEFORE" "$ZRAM_AFTER" <<'PYEOF'
import json, statistics, sys

res_path, runs_s, temp_s, temp_e, ram_b, ram_a, zram_b, zram_a = sys.argv[1:9]
runs = int(runs_s)

with open(res_path, "r", encoding="utf-8") as f:
    rows = [json.loads(line) for line in f if line.strip()]

model = rows[-1]["model"]
reply = rows[-1]["reply"]

def stats_row(label, vals, unit, prec=2):
    lo, hi = min(vals), max(vals)
    avg, med = statistics.mean(vals), statistics.median(vals)
    sd = statistics.stdev(vals) if len(vals) > 1 else 0.0
    mad = statistics.median([abs(x - med) for x in vals])
    cv = (sd / avg * 100.0) if avg > 0 else 0.0
    fmt = f"{{:.{prec}f}}"
    return (
        f"{label:<16} | {fmt.format(lo):>8} | {fmt.format(hi):>8} | "
        f"{fmt.format(avg):>8} | {fmt.format(med):>8} | "
        f"+/-{fmt.format(sd):<6} ({cv:4.1f}%) | +/-{fmt.format(mad):<6} {unit}"
    )

print("========================================================================================")
print(f"                        AEGIS BENCHMARK REPORT ({runs} run{'s' if runs > 1 else ''})")
print("========================================================================================")
print(f"Model:           {model}")

if runs == 1:
    r = rows[0]
    print(f"Prompt Eval:     {r['p_tps']:.2f} tok/s ({r['p_tok']} tokens, TTFT: {r['ttft_ms']:.0f} ms)")
    print(f"Generation:      {r['g_tps']:.2f} tok/s ({r['g_tok']} tokens)")
    print(f"Wall Time:       {r['wall_s']:.2f} s")
else:
    print(f"{'Metric':<16} | {'Lowest':>8} | {'Highest':>8} | {'Average':>8} | {'Median':>8} | {'Dev/Avg (CV%)':<16} | {'Dev/Med (MAD)'}")
    print("-" * 88)
    print(stats_row("Gen Speed",   [r["g_tps"]   for r in rows], "tok/s", 2))
    print(stats_row("Prompt Eval", [r["p_tps"]   for r in rows], "tok/s", 2))
    print(stats_row("TTFT",        [r["ttft_ms"] for r in rows], "ms",    0))
    print(stats_row("Wall Time",   [r["wall_s"]  for r in rows], "s",     2))
    print(stats_row("CPU Temp",    [r["temp_c"]  for r in rows], "C",     1))

    first_g, last_g = rows[0]["g_tps"], rows[-1]["g_tps"]
    drift = ((last_g - first_g) / first_g * 100.0) if first_g > 0 else 0.0
    print("-" * 88)
    print(f"Thermal Drift:   Run 1 -> Run {runs}: {first_g:.2f} -> {last_g:.2f} tok/s ({drift:+.1f}%)")

print(f"RAM (Pre/Post):  {ram_b} -> {ram_a}")
print(f"ZRAM (Pre/Post): {zram_b} -> {zram_a}")
print(f"CPU Temp:        {temp_s}C -> {temp_e}C")
print("----------------------------------------------------------------------------------------")
print("Sample Output (Last Run):")
print(reply)
print("========================================================================================")
PYEOF
)

    echo "$REPORT"

    mkdir -p "$LOG_DIR"
    OUT_FILE="$LOG_DIR/bench_$(date +%Y%m%d_%H%M%S)_${RUNS}x.txt"
    printf "%s\n" "$REPORT" > "$OUT_FILE"
    echo "[+] Saved report to $OUT_FILE"
}
