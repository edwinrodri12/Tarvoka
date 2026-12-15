#!/usr/bin/env python3
"""Review exact native PCM; optional loop DC audition, never a bank replacement."""
import argparse
import array
import hashlib
import io
import json
import math
from pathlib import Path
import re
import sys
import wave
import zipfile

RATE = 22050
SCALE = 32768
DC_REVIEW = 0.02  # engineering review threshold, not a listening approval


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def read_specs(path):
    m = json.loads(path.read_text(encoding="utf-8"))
    require(m.get("schema") == 1 and isinstance(m.get("cues"), dict), "invalid native manifest")
    specs = {}
    for name, row in m["cues"].items():
        require(re.fullmatch(r"[a-z0-9_]+", name) and type(row.get("bytes")) is int and row["bytes"] > 0 and row["bytes"] % 2 == 0 and type(row.get("loop")) is bool and re.fullmatch(r"[a-f0-9]{64}", row.get("pcm_sha256", "")), "invalid native manifest row")
        specs[name] = (row["bytes"] // 2, row["loop"], row["pcm_sha256"])
    require(m.get("count") == len(specs) and m.get("loops") == sum(x[1] for x in specs.values()) and m.get("pcm_bytes") == sum(x[0] * 2 for x in specs.values()), "native manifest totals differ")
    return specs


def read_wav(raw, name, frames):
    require(44 <= len(raw) <= 512 * 1024, "invalid WAV size: " + name)
    with wave.open(io.BytesIO(raw), "rb") as w:
        require((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) == (1, 2, RATE, "NONE"), "invalid WAV format: " + name)
        require(w.getnframes() == frames, "unexpected frame count: " + name)
        pcm = w.readframes(frames)
        require(len(pcm) == 2 * frames, "truncated PCM: " + name)
    values = array.array("h", pcm)
    if sys.byteorder != "little":
        values.byteswap()
    return pcm, values


def stats(x, loop):
    mean = math.fsum(x) / len(x)
    peak = max(map(abs, x))
    energy = math.fsum(v * v for v in x) / len(x)
    row = dict(frames=len(x), loop=loop, peak_pcm=peak,
               dc=mean / SCALE, rms=math.sqrt(energy) / SCALE,
               ac_rms=math.sqrt(max(0, energy - mean * mean)) / SCALE,
               clipped_samples=sum(v in (-32768, 32767) for v in x))
    if loop:
        jumps = sorted(abs(b - a) for a, b in zip(x, x[1:]))
        seam = abs(x[-1] - x[0])
        row.update(seam_pcm=seam, interior_jump_p95_pcm=jumps[math.ceil(0.95 * len(jumps)) - 1],
                   interior_jump_max_pcm=jumps[-1])
    return row


def dc_candidate(x):
    mean = math.fsum(x) / len(x)
    peak = max(map(abs, x))
    centered_peak = max(abs(v - mean) for v in x)
    gain = min(1.0, peak / centered_peak) if centered_peak else 1.0
    y = array.array("h", (round((v - mean) * gain) for v in x))
    require(len(y) == len(x) and max(map(abs, y)) <= peak, "candidate peak or length changed")
    require(abs(math.fsum(y) / len(y)) <= 1.0, "candidate DC exceeds one PCM unit")
    return y, gain


def wav_bytes(x):
    raw = array.array("h", x)
    if sys.byteorder != "little":
        raw.byteswap()
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(raw.tobytes())
    return buffer.getvalue()


def audit(wavs, manifest, reference):
    specs = read_specs(manifest)
    ref = json.loads(reference.read_text(encoding="utf-8"))
    require(ref.get("schema") == 1 and ref.get("sample_rate") == RATE, "invalid reference")
    report = dict(schema=1, scope="exact native PCM acoustic measurements; not listening approval", sample_rate=RATE,
                  dc_review_threshold=DC_REVIEW, cues={}, candidates={})
    rows, audition = {}, {}
    with zipfile.ZipFile(wavs) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) and set(names) == {n + ".wav" for n in specs}, "archive cue inventory differs")
        for name, (frames, loop, pcm_hash) in sorted(specs.items()):
            info = z.getinfo(name + ".wav")
            require(info.file_size <= 512 * 1024, "oversized WAV")
            original = z.read(info)
            pcm, x = read_wav(original, name, frames)
            require(sha(pcm) == pcm_hash, "native manifest PCM differs: " + name)
            rows[name] = dict(bytes=len(pcm), pcm_sha256=sha(pcm))
            row = stats(x, loop)
            report["cues"][name] = row
            if loop and abs(row["dc"]) >= DC_REVIEW:
                y, gain = dc_candidate(x)
                variant = wav_bytes(y)
                after = stats(y, True)
                report["candidates"][name] = dict(gain=gain, original_sha256=sha(original), audition_sha256=sha(variant), after=after)
                audition[name + "/original.wav"] = original
                audition[name + "/dc_centered_review_only.wav"] = variant
    identity = sha(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode())
    total = sum(r["bytes"] for r in rows.values())
    require(ref.get("identity_sha256") == identity and ref.get("count") == len(rows) and ref.get("pcm_bytes") == total, "pinned native PCM differs")
    report.update(identity_sha256=identity, count=len(rows), pcm_bytes=total, loops=sum(x[1] for x in specs.values()),
                  clipped_samples=sum(x["clipped_samples"] for x in report["cues"].values()),
                  candidate_count=len(report["candidates"]),
                  note="DC audition preserves durations and original peak bound, not exact identity. No seam redesign, no automatic approval or runtime update.")
    return report, audition


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--wavs", type=Path, required=True)
    p.add_argument("--manifest", type=Path, required=True)
    p.add_argument("--reference", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--audition", type=Path, help="optional NEW review-only ZIP, never overwrite a source archive")
    args = p.parse_args()
    require(not args.output.exists() and (args.audition is None or not args.audition.exists()), "refuse to overwrite any output")
    require(args.audition is None or args.output.resolve() != args.audition.resolve(), "outputs must differ")
    report, audition = audit(args.wavs, args.manifest, args.reference)
    raw = (json.dumps(report, indent=2, sort_keys=True) + "\n").encode()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("xb") as out:
        out.write(raw)
    if args.audition:
        args.audition.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(args.audition, "x", compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("REVIEW_ONLY.txt", "Compare original and DC-centered WAVs. No runtime or reference replacement. Loop boundaries not redesigned.\n")
            z.writestr("acoustic-review.json", raw)
            for name, data in sorted(audition.items()):
                z.writestr(name, data)
    print(f"PASS pinned PCM measurement: {report['count']} cues, {report['loops']} loops, {report['clipped_samples']} clipped samples; {report['candidate_count']} DC audition candidates")


if __name__ == "__main__":
    main()
