#!/usr/bin/env python3
"""Replay exact extended or final native evidence ZIP without extracting files.
A valid failed run is evidence, not a certificate; --require-pass rejects it.
Final mode requires the independently retained exact suite-plan file.
"""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import re
import struct
import tarfile
import wave
import zipfile

PREFIX = "joint-audio-evidence/"
PCM = "d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661"
WINDOWS = ("idle", "single_tank", "eight_explosion_default", "eight_explosion_max",
           "eight_tank_max", "eight_cannon_max_request", "two_pools_tank",
           "staggered_explosion", "mixed_with_rain", "muted", "restored_idle")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def stream_digest(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        h.update(chunk)
    return h.hexdigest()


def validate_suite_inventory(read, lines, names, expected_mode, expected_plan=None):
    counts = {"extended": 38, "final-native": 59}
    require(expected_mode in counts, "unsupported scope")
    require(lines("scope.txt") == ["ORIGINALS_ONLY; mode=" + expected_mode + "; Linux Dummy audio; no Android, Web or release approval"], "wrong scope")
    if expected_mode == "final-native":
        require(expected_plan is not None, "independent final suite plan required")
    if expected_plan is not None:
        require(read("planned_extended.tsv") == expected_plan, "suite plan differs from independent reference")
    plan = [row.split("\t") for row in lines("planned_extended.tsv")]
    require(all(3 <= len(r) <= 5 and r[1] in ("display", "headless") and all(r) for r in plan), "invalid plan row")
    planned = [r[0] for r in plan]
    rows = [row.split("\t") for row in lines("suite_results.tsv")]
    require(len(planned) == len(set(planned)) == len(rows) == counts[expected_mode], "incomplete suite inventory")
    require(all(len(r) == 3 and re.fullmatch(r"test_[a-z0-9_]+", r[0]) and r[1].isdigit() for r in rows), "invalid suite row")
    require([r[0] for r in rows] == planned == lines("attempted_suites.txt"), "attempted inventory mismatch")
    passed = [r[0] for r in rows if r[1:] == ["0", "pass"]]
    require(all(r[2] != "pass" or r[1] == "0" for r in rows), "invalid pass status")
    require(passed == lines("completed_suites.txt"), "completed inventory mismatch")
    success = len(passed) == len(rows)
    status = lines("status.txt")
    require(status == ["PASS_FOCUSED_LINUX_NATIVE_ONLY"] if success else len(status) == 1 and status[0].startswith("FAIL_OR_INCOMPLETE"), "contradictory final status")
    require(all(PREFIX + name + ".log" in names for name in planned), "missing suite log")
    if expected_mode == "final-native":
        diagnostic = re.compile(r"SCRIPT ERROR:|(^|\s)ERROR:|Parse Error:|Import failed|Assertion failed|ObjectDB instances leaked|resources still in use at exit")
        for name, _, marker, *extras in plan:
            pattern = re.compile(marker)
            if name not in passed:
                continue
            log = lines(name + ".log")
            require(not any(diagnostic.search(line) for line in log), "rejected diagnostic in passed suite: " + name)
            require(any(pattern.search(line) for line in log), "missing primary marker in passed suite: " + name)
            require(all(extra in log for extra in extras), "missing supplementary marker in passed suite: " + name)
    return rows, passed, success


def replay(path, expected_sha, expected_source, expected_mode="extended", expected_plan=None):
    with path.open("rb") as f:
        require(stream_digest(f) == expected_sha, "archive digest mismatch")
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "duplicate ZIP path")
        require(sum(i.file_size for i in z.infolist()) <= 1024**3, "oversized archive")
        read = lambda n: z.read(PREFIX + n)
        lines = lambda n: read(n).decode("utf-8").splitlines()
        require(lines("source_commit.txt") == [expected_source], "wrong source")
        hashes = {}
        for line in lines("SHA256SUMS"):
            match = re.fullmatch(r"([0-9a-f]{64})  \./([A-Za-z0-9_.-]+)", line)
            require(match is not None, "invalid manifest row")
            value, name = match.groups()
            require(name not in hashes and name != "SHA256SUMS", "duplicate manifest path")
            with z.open(PREFIX + name) as f:
                require(stream_digest(f) == value, "evidence digest mismatch: " + name)
            hashes[name] = value
        require(set(PREFIX + n for n in hashes) | {PREFIX + "SHA256SUMS"} == {n for n in names if n.startswith(PREFIX)}, "unhashed evidence path")
        rows, passed, success = validate_suite_inventory(read, lines, names, expected_mode, expected_plan)
        receipt = json.loads(read("extended-pcm-identity.json"))
        bank = json.loads(read("sfx-manifest.json"))
        raw, wavs, seen = {}, {}, set()
        with z.open(PREFIX + "extended-raw-evidence.tar") as f, tarfile.open(fileobj=f, mode="r|") as t:
            for member in t:
                name = member.name
                if not member.isfile():
                    continue
                wanted_wav = re.fullmatch(r"qa_sfx_wavs/([a-z0-9_]+)\.wav", name)
                wanted_raw = re.fullmatch(r"receipts/headroom_(\w+)\.f32le", name)
                if not (wanted_wav or wanted_raw or name == "receipts/headroom-independent.json"):
                    continue
                require(name not in seen and 0 < member.size <= 4*1024**2, "duplicate or oversized sample: " + name)
                seen.add(name)
                data = t.extractfile(member).read()
                if wanted_wav:
                    with wave.open(io.BytesIO(data)) as w:
                        require((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) == (1,2,22050,"NONE"), "wrong PCM format")
                        pcm = w.readframes(w.getnframes())
                        require(len(pcm) == 2*w.getnframes() and len(pcm)>0, "truncated WAV")
                    wavs[wanted_wav[1]] = {"bytes":len(pcm), "pcm_sha256":digest(pcm)}
                else:
                    raw[name] = data
        identity = digest(json.dumps(wavs, sort_keys=True, separators=(",", ":")).encode())
        require(len(wavs) == 67 and sum(r["bytes"] for r in wavs.values()) == 3352912 and identity == PCM, "V32 PCM mismatch")
        require(wavs == receipt["cues"] and receipt["identity_sha256"] == PCM, "PCM receipt mismatch")
        require(set(bank["cues"]) == set(wavs) and all({k:row[k] for k in ("bytes","pcm_sha256")} == wavs[n] for n,row in bank["cues"].items()), "baked PCM mismatch")
        require(bank["loops"] == sum(row["loop"] for row in bank["cues"].values()) == 18, "loop count mismatch")
        report = json.loads(raw.pop("receipts/headroom-independent.json"))
        require([r["name"] for r in report["windows"]] == list(WINDOWS), "headroom window inventory mismatch")
        require(set(raw) == {"receipts/headroom_"+n+".f32le" for n in WINDOWS}, "raw capture inventory mismatch")
        peaks, frames = {}, 0
        for row in report["windows"]:
            n = row["name"]
            data = raw["receipts/headroom_"+n+".f32le"]
            require(len(data)==row["frames"]*8 and len(data)>0 and digest(data)==row["sha256"], "raw capture identity mismatch: "+n)
            values = [v for pair in struct.iter_unpack("<ff",data) for v in pair]
            require(all(math.isfinite(v) for v in values), "nonfinite capture: "+n)
            peak = max(map(abs,values)); rms = math.sqrt(math.fsum(v*v for v in values)/len(values))
            require(math.isclose(peak,row["peak"],abs_tol=1e-7) and math.isclose(rms,row["rms"],abs_tol=1e-7), "capture statistics mismatch: "+n)
            require(peak<=.90 and (peak<=.0001 if n in ("idle","muted","restored_idle") else peak>=.01 and rms>=.0003), "headroom or signal failure: "+n)
            peaks[n]=peak; frames+=row["frames"]
        return {"source":expected_source,"archive_sha256":expected_sha,"verified_files":len(hashes),"attempted":len(rows),"passed":len(passed),"failed":[r for r in rows if r[2]!="pass"],"native_pass":success,"pcm_identity":identity,"capture_frames":frames,"capture_peaks":peaks,"mode":expected_mode,"scope":"native Linux digital evidence only"}


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path); p.add_argument("--sha256",required=True); p.add_argument("--source",required=True)
    p.add_argument("--mode",choices=("extended","final-native"),default="extended")
    p.add_argument("--plan",type=Path,help="independent trusted suite-plan TSV (required for final-native)")
    p.add_argument("--require-pass",action="store_true"); args=p.parse_args()
    if args.mode == "final-native" and args.plan is None:
        p.error("--mode final-native requires --plan")
    result=replay(args.archive,args.sha256,args.source,args.mode,args.plan.read_bytes() if args.plan else None)
    print(json.dumps(result,indent=2,sort_keys=True))
    if args.require_pass and not result["native_pass"]:
        raise SystemExit(1)
