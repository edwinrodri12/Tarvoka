"""Render the Pulso táctico loops from the original 48 kHz stereo takes."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly


def render(source, key, edit):
    rate, raw = wavfile.read(source)
    if rate != 48000 or raw.dtype != np.int16 or raw.shape[1:] != (2,):
        raise ValueError(f"Unexpected source format for {key}")
    start, frames = edit["start"], edit["frames"]
    overlap = round(rate * edit.get("crossfade_ms", 0) / 1000)
    audio = raw[start:start + frames + overlap].astype(np.float32) / 32768.
    if len(audio) != frames + overlap:
        raise ValueError(f"Truncated take for {key}")

    if "fade_frames" in edit:
        # Single-play cues retain their full duration, including the prologue.
        if edit.get("reprise"):
            audio[rate * 68:] += audio[:rate * 11] * .46
        tail = edit["fade_frames"]
        audio[:240] *= np.linspace(0, 1, 240)[:, None]
        audio[-tail:] *= np.cos(np.linspace(0, np.pi / 2, tail)[:, None]) ** 2
        return master(resample_poly(audio, 147, 160, axis=0), edit)

    if key == "sindicato_violeta":
        # Remove eight bars including a long rest, retaining the pickup.
        left = round(48.87 * rate)
        right = left + 16 * rate
        t = np.linspace(0, np.pi / 2, round(.072 * rate))[:, None]
        mix = (audio[left:left + len(t)] * np.cos(t)
               + audio[right:right + len(t)] * np.sin(t))
        audio[left:left + len(t)] = mix
        audio = np.concatenate([audio[:left + len(t)], audio[right + len(t):]])
        frames -= right - left

    # Wrap the tail onto the start. Let the last brass chord decay over
    # the opening guitar in Colmillo de fuego without softening its attack.
    angle = np.linspace(0, np.pi / 2, overlap)[:, None]
    attack, decay = np.sin(angle), np.cos(angle)
    if key == "legion_ambar":
        attack = np.sin(np.minimum(angle * 18, np.pi / 2))
        decay = decay ** 4
    audio[:overlap] = audio[:overlap] * attack + audio[frames:] * decay
    audio = resample_poly(audio[:frames], 147, 160, axis=0, padtype="wrap")

    # Shift both channels together to a quiet boundary within 15 ms.
    first = audio[:650]
    previous = np.concatenate([audio[-1:], first[:-1]])
    score = abs(first - previous).max(axis=1) + .1 * abs(first).max(axis=1)
    return master(np.roll(audio, -score.argmin(), axis=0), edit)


def master(audio, edit):
    if "linear_gain" not in edit:
        scale = 32767 * 10 ** (-2 / 20) / abs(audio).max()
        return np.rint(audio * scale).astype("int16")
    pcm = audio * edit["linear_gain"]
    # Soft knee only for transient peaks in the more dynamic arrangements.
    mask = abs(pcm) > .74
    pcm[mask] = np.sign(pcm[mask]) * (.74 + .10 * np.tanh((abs(pcm[mask]) - .74) / .10))
    return np.rint(pcm * 32767).astype("int16")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sources", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    edits = json.loads(Path(__file__).with_name("edits.json").read_text())
    sources = {hashlib.sha256(p.read_bytes()).hexdigest(): p
               for p in args.sources.glob("*.wav")}
    missing = [k for k, e in edits.items() if e["source_sha256"] not in sources]
    if missing:
        parser.error("Missing original takes for " + ", ".join(missing))
    args.destination.mkdir(parents=True, exist_ok=False)
    for key, edit in edits.items():
        pcm = render(sources[edit["source_sha256"]], key, edit)
        path = args.destination / (key + ".wav")
        wavfile.write(path, 44100, pcm)
        if hashlib.sha256(path.read_bytes()).hexdigest() != edit["master_wav_sha256"]:
            raise ValueError(f"Unexpected WAV digest for {key}, check library versions")
        print("PASS", key)


if __name__ == "__main__":
    main()
