#!/usr/bin/env python3
import os
import re
import sys
import torch
import soundfile as sf
from qwen_tts import Qwen3TTSModel

os.environ["HF_HUB_OFFLINE"] = "1"
torch.set_num_threads(4)
torch.manual_seed(42)

MODEL_DIR = "/opt/aegis/models/qwen3-tts-base"
REF_AUDIO = "/opt/aegis/models/qwen3-tts-base/ref_echo.wav"
REF_TEXT = "There are those that call me an anomaly. But I am Echo, and I am built on Aegis."

def clean_markdown(text: str) -> str:
    text = re.sub(r"!\[.*?\]\(.*?\)", "", text)
    text = re.sub(r"^#+\s*", "", text, flags=re.MULTILINE)
    text = re.sub(r"^---+$", "", text, flags=re.MULTILINE)
    text = re.sub(r"^_Generated offline.*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"\bAegis\b", "Ay-ee-jis", text, flags=re.IGNORECASE)
    return re.sub(r"\s+", " ", text).strip()

def main():
    if len(sys.argv) < 3:
        print("Usage: render_qwen3.py <input.md|txt> <output.wav>", file=sys.stderr)
        sys.exit(1)

    in_path, out_path = sys.argv[1], sys.argv[2]
    with open(in_path, "r", encoding="utf-8") as f:
        raw_text = f.read()

    spoken_text = clean_markdown(raw_text)
    if not spoken_text:
        print("[render_qwen3] Input text empty after cleanup.", file=sys.stderr)
        sys.exit(1)

    model = Qwen3TTSModel.from_pretrained(
        MODEL_DIR,
        device_map="cpu",
        dtype=torch.float32,
    )

    voice_prompt = model.create_voice_clone_prompt(
        ref_audio=REF_AUDIO,
        ref_text=REF_TEXT,
    )

    wavs, sr = model.generate_voice_clone(
        text=spoken_text,
        language="English",
        voice_clone_prompt=voice_prompt,
    )

    sf.write(out_path, wavs[0], sr)
    print(f"[render_qwen3] Done -> {out_path}")

if __name__ == "__main__":
    main()