#!/usr/bin/env python3
"""Portable original SFX reference renderer; no third-party dependencies.
Read the actual Godot bank specifications, not a duplicated cue list.
Optional --godot-wavs checks engine PCM against this independent renderer.
"""
import argparse
import array
import csv
import json
import math
import re
import sys
import wave
from pathlib import Path

RATE = 22050
ROOT = Path(__file__).resolve().parents[1]
BANK = ROOT / "scripts/audio/SfxBankV1.gd"

def specs():
    source = BANK.read_text(encoding="utf-8")
    match = re.search(r"const SPECS := \{(.*?)\n\}", source, re.S)
    if not match:
        raise ValueError("Bank SPECS not found")
    result = json.loads("{" + match.group(1) + "}")
    if not result or any(len(v) != 9 for v in result.values()):
        raise ValueError("Invalid bank schema")
    return result

def render(cue, p):
    frames = int(float(p[0]) * RATE)
    pcm = array.array("h")
    seed = 19731
    for char in cue:
        seed = (seed * 31 + ord(char)) & 0xffffffff
    low = slow = prev = 0.0
    looped = bool(p[8])
    environment = cue in ("rain", "snow_wind", "wind", "waves", "fire_loop")
    seam = int(0.055 * RATE)
    for i in range(frames):
        t = i / RATE
        seed = (seed * 1664525 + 1013904223) & 0xffffffff
        raw = seed / 2147483647.5 - 1.0
        low += (raw - low) * 0.045
        slow += (raw - slow) * 0.002
        bright = raw - prev
        prev = raw
        body = math.sin(math.tau * p[1] * t)
        harmonic = math.sin(math.tau * p[4] * t) if p[4] > 0 else 0.0
        noise = 0.53 * raw + 0.31 * low + 0.16 * bright
        value = 0.0
        if looped:
            if environment:
                swell = 0.65 + 0.35 * math.sin(math.tau * t / p[0])
                if cue == "rain":
                    value = 0.38 * raw + 0.16 * bright + 0.25 * low
                    value += 0.35 * raw if abs(raw) > 0.965 else 0.0
                elif cue == "fire_loop":
                    value = 0.25 * raw + 0.24 * low
                    value += 0.55 * raw if abs(raw) > 0.985 else 0.0
                else:
                    value = (0.16 * raw + 0.62 * low + 0.22 * slow) * swell
            else:
                pulse = 0.67 + 0.33 * math.sin(math.tau * p[1] * t)
                value = (noise * p[2] + body * p[3] + 0.12 * harmonic) * pulse
            value *= min(1.0, min(i, frames - 1 - i) / seam)
        else:
            for shot in range(int(p[6])):
                age = t - shot * p[7]
                if age < 0:
                    continue
                env = min(1.0, age / 0.003) * math.exp(-age * p[5])
                bass = math.sin(math.tau * p[1] * (age + 0.018 * (1.0 - math.exp(-age * 30.0))))
                metal = (math.sin(math.tau * p[4] * age) * math.exp(-age * 24.0)) if p[4] > 0 else 0.0
                texture = noise
                if cue in ("thunder", "explosion_heavy", "artillery", "naval_cannon", "sinking_hull", "airframe_crash"):
                    texture = 0.35 * raw + 1.1 * low
                value += env * (texture * p[2] + bass * p[3] + 0.22 * metal)
            value *= max(0.0, min(1.0, (frames - 1 - i) / (0.035 * RATE)))
        pcm.append(int(math.tanh(value * 1.25) * 26000.0))
    return pcm

def write_wav(path, pcm):
    data = array.array("h", pcm)
    if sys.byteorder != "little":
        data.byteswap()
    with wave.open(str(path), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(data.tobytes())

def read_wav(path):
    with wave.open(str(path), "rb") as stream:
        if (stream.getnchannels(), stream.getsampwidth(), stream.getframerate()) != (1, 2, RATE):
            raise ValueError(f"{path}: unexpected WAV format")
        pcm = array.array("h")
        pcm.frombytes(stream.readframes(stream.getnframes()))
    if sys.byteorder != "little":
        pcm.byteswap()
    return pcm

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--godot-wavs", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    total = 0
    rows = []
    for cue, p in specs().items():
        pcm = render(cue, p)
        peak = max(map(abs, pcm))
        if not (150 < peak <= 26000 and pcm[0] == pcm[-1] == 0):
            raise ValueError(f"{cue}: invalid waveform")
        write_wav(args.output / (cue + ".wav"), pcm)
        max_delta = rms_delta = ""
        if args.godot_wavs:
            other = read_wav(args.godot_wavs / (cue + ".wav"))
            if len(other) != len(pcm):
                raise ValueError(f"{cue}: different sample count")
            differences = [int(a) - int(b) for a, b in zip(pcm, other)]
            max_delta = max(map(abs, differences))
            rms_delta = math.sqrt(sum(d*d for d in differences) / len(differences))
            # Allow tiny floating-point implementation differences, not a
            # different waveform, RNG sequence, clipping or sample timing.
            if max_delta > 16 or rms_delta > 2.0:
                raise ValueError(f"{cue}: PCM differs from Godot (peak={max_delta}, rms={rms_delta})")
        total += len(pcm) * 2
        rows.append([cue, len(pcm), peak, bool(p[8]), max_delta, rms_delta])
    if total >= 4 * 1024 * 1024:
        raise ValueError("PCM cache budget exceeded")
    with (args.output / "validation.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["cue", "frames", "peak_pcm", "loop", "max_engine_delta", "rms_engine_delta"])
        writer.writerows(rows)
    print(f"PASS portable SFX reference: {len(rows)} cues; {total} PCM bytes; engine comparison={bool(args.godot_wavs)}")

if __name__ == "__main__":
    main()
