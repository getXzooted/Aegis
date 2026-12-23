#!/usr/bin/env python3
import os
import re
import sys
import time
import numpy as np
import torch
import soundfile as sf
from qwen_tts import Qwen3TTSModel

os.environ["HF_HUB_OFFLINE"] = "1"
torch.set_num_threads(4)
torch.manual_seed(42)

MODEL_DIR = "/opt/aegis/models/qwen3-tts-base"
REF_AUDIO = "/opt/aegis/models/qwen3-tts-base/ref_echo.wav"
REF_TEXT = "There are those that call me an anomaly. But I am Echo, and I am built on Aegis."

MAX_TEMP_C = int(os.environ.get("MAX_TEMP_C", 75))
COOLDOWN_SEC = int(os.environ.get("COOLDOWN_SEC", 90))
PARA_PAUSE_SEC = float(os.environ.get("PARA_PAUSE_SEC", 0.45))
THERMAL_ZONE = "/sys/class/thermal/thermal_zone0/temp"


def get_temp_c() -> float:
    try:
        with open(THERMAL_ZONE, "r", encoding="utf-8") as f:
            return int(f.read().strip()) / 1000.0
    except OSError:
        return 0.0


def thermal_guard() -> None:
    t = get_temp_c()
    if t >= MAX_TEMP_C:
        print(
            f"[render_qwen3] Thermal guard: CPU at {t:.1f}°C (>= {MAX_TEMP_C}°C). "
            f"Cooling for {COOLDOWN_SEC}s...",
            flush=True,
        )
        time.sleep(COOLDOWN_SEC)


def clean_markdown(text: str) -> str:
    text = re.sub(r"!\[.*?\]\(.*?\)", "", text)
    text = re.sub(r"^#+\s*", "", text, flags=re.MULTILINE)
    text = re.sub(r"^---+$", "", text, flags=re.MULTILINE)
    text = re.sub(r"^_Generated offline.*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"\bAegis\b", "Ay-ee-jis", text, flags=re.IGNORECASE)
    return re.sub(r"\n{2,}", "\n\n", text).strip()


def split_chunks(text: str) -> list[str]:
    chunks: list[str] = []
    for para in text.split("\n\n"):
        para = re.sub(r"\s+", " ", para).strip()
        if para:
            chunks.append(para)
    return chunks


def main() -> None:
    if len(sys.argv) < 3:
        print("Usage: render_qwen3.py <input.md|txt> <output.wav>", file=sys.stderr)
        sys.exit(1)

    in_path, out_path = sys.argv[1], sys.argv[2]
    with open(in_path, "r", encoding="utf-8") as f:
        raw_text = f.read()

    spoken_text = clean_markdown(raw_text)
    chunks = split_chunks(spoken_text)
    if not chunks:
        print("[render_qwen3] Input text empty after cleanup.", file=sys.stderr)
        sys.exit(1)

    print(f"[render_qwen3] Split into {len(chunks)} paragraph chunks.", flush=True)
    print(f"[render_qwen3] Loading model from {MODEL_DIR}...", flush=True)
    model = Qwen3TTSModel.from_pretrained(
        MODEL_DIR,
        device_map="cpu",
        dtype=torch.float32,
    )
    voice_prompt = model.create_voice_clone_prompt(
        ref_audio=REF_AUDIO,
        ref_text=REF_TEXT,
    )

    audio_segments = []
    sample_rate = None
    total_start = time.time()

    for idx, chunk in enumerate(chunks, start=1):
        thermal_guard()
        t0 = time.time()
        temp_now = get_temp_c()
        print(
            f"[chunk {idx}/{len(chunks)}] ({len(chunk)} chars | CPU {temp_now:.1f}°C) rendering...",
            flush=True,
        )
        wavs, sr = model.generate_voice_clone(
            text=chunk,
            language="English",
            voice_clone_prompt=voice_prompt,
        )
        seg = np.asarray(wavs[0], dtype=np.float32)
        audio_segments.append(seg)
        sample_rate = sr
        if idx < len(chunks):
            audio_segments.append(np.zeros(int(sr * PARA_PAUSE_SEC), dtype=np.float32))
        print(
            f"[chunk {idx}/{len(chunks)}] done in {time.time() - t0:.1f}s "
            f"(total elapsed: {(time.time() - total_start)/60:.1f}m)",
            flush=True,
        )

    final_audio = np.concatenate(audio_segments)
    sf.write(out_path, final_audio, sample_rate)
    print(
        f"[render_qwen3] Done in {(time.time() - total_start)/60:.1f}m -> {out_path}",
        flush=True,
        )


if __name__ == "__main__":
    main()