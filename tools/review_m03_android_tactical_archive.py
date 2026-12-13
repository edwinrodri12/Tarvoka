"""Replay an exact hosted M03 tactical Android archive against its original checkout."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from review_m03_cross_proof import commit, digest, need, read_zip
from review_m03_material_delta import native_frame_rgb
from verify_m03_android_tactical import audit as audit_runtime, FRAMES

PKG = "com.edwinrodri12.tarvoka.m03tacticalqa"
CANONICAL = "tests/test_m03_tactical_v1.gd"
SOURCES = {
    CANONICAL, "tools/prepare_m03_android_tactical.py",
    "tools/qa/m03_android_tactical.sh", "tools/verify_m03_android_tactical.py",
    "scripts/ui/M03CorvetteV1.gd", "scripts/ui/M03StudioControlsV1.gd",
    "scripts/ui/M03StudioFrameV1.gd", "scripts/ui/BattleTerrain3D.gd",
    "scripts/core/BattleSession.gd", "scripts/core/UnitRoles.gd",
    "scripts/core/ModernArsenal.gd", "scripts/ui/FactionIdentity.gd",
    "scripts/ui/VisualStyle.gd", "project.godot", "export_presets.cfg",
}
GENERATED = {"qa_android_m03_tactical/runner.gd", "qa_android_m03_tactical/runner.tscn"}
APK = "build/TARVOKA-m03-tactical-qa.apk"
PASS = "PASS M03 Android tactical: actual fleet, fog, LOD, water movement and combat render evidence"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def manifest(raw, expected):
    rows = {}
    for line in raw.decode("utf-8").splitlines():
        match = re.fullmatch(r"([0-9a-f]{64}) [ *](.+)", line)
        need(match is not None, "invalid SHA manifest line")
        value, name = match.groups()
        need(name in expected and name not in rows, "unexpected or duplicate SHA manifest path")
        rows[name] = value
    need(set(rows) == expected, "incomplete SHA manifest")
    return rows

def verify_sources(archive, source, expected_commit):
    actual = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=source, text=True).strip()
    need(commit(expected_commit) and actual == expected_commit and
         archive["source_commit.txt"].decode().strip() == actual, "source commit mismatch")
    rows = manifest(archive["source.sha256"], SOURCES)
    for path, value in rows.items():
        need(sha((source/path).read_bytes()) == value, "source hash mismatch: " + path)
    generated = manifest(archive["generated-runner.sha256"], GENERATED)
    with tempfile.TemporaryDirectory() as temp:
        out = Path(temp)
        subprocess.run([sys.executable, "-B", str(source/"tools/prepare_m03_android_tactical.py"),
                        str(out)], cwd=source, check=True)
        for path, value in generated.items():
            need(sha((out/Path(path).name).read_bytes()) == value, "generated runner mismatch: " + path)
    return len(rows), len(generated)

def verify_device(archive):
    def txt(name):
        return archive[name].decode("utf-8", errors="strict")
    need(txt("device_sdk.txt").strip() == "33", "Android API mismatch")
    need("x86_64" in txt("device_abis.txt").strip().split(","), "Android ABI mismatch")
    need("package:"+PKG not in txt("initial-packages.txt").splitlines(), "package already installed")
    need("Success" in txt("install.txt").splitlines(), "APK install not confirmed")
    need("package: name='"+PKG+"' versionCode='1'" in txt("badging.txt"), "APK package identity")
    entries = txt("entries.txt").splitlines()
    need("lib/x86_64/libgodot_android.so" in entries and
         not any(re.match(r"lib/(arm64-v8a|armeabi-v7a|x86)/", p) for p in entries),
         "APK ABI inventory")
    need("certificate SHA-256 digest:" in txt("signing.txt"), "APK signature receipt")
    log = txt("runtime-logcat.txt")
    need("M03_ANDROID_TACTICAL_PASS" in log and
         not re.search(r"M03_ANDROID_TACTICAL_FAIL|FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|M03 battle:", log, re.I),
         "runtime pass/fail receipt")
    return manifest(archive["apk.sha256"], {APK})[APK]

def verify_report(raw, expected):
    lines = raw.decode("utf-8").splitlines()
    need(len(lines) == 2 and lines[1] == PASS, "independent report inventory")
    need(json.loads(lines[0]) == expected, "independent report differs from replay")

def sampled_colors(rgb, width=900, height=650, step=8):
    need(len(rgb) == width*height*3, "sample RGB dimensions")
    # The existing decoder returns bytearray; normalize once, preserving exact values.
    pixels = bytes(rgb)
    return len({pixels[(y*width+x)*3:(y*width+x)*3+3]
                for y in range(0,height,step) for x in range(0,width,step)})

def audit_archive(path, expected_digest, source, expected_commit):
    need(digest(expected_digest) and sha(path.read_bytes()) == expected_digest, "archive SHA256 mismatch")
    archive = read_zip(path)
    source_count, generated_count = verify_sources(archive, source, expected_commit)
    apk_sha = verify_device(archive)
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        runtime = root/"runtime"
        runtime.mkdir()
        need({n for n in archive if n.startswith("runtime/") and n.endswith(".png")} ==
             {"runtime/"+name for name in FRAMES}, "archive frame inventory")
        for name in FRAMES | {"receipt.json"}:
            (runtime/name).write_bytes(archive["runtime/"+name])
        report = audit_runtime(root, source/CANONICAL)
        verify_report(archive["independent.json.log"], report)
        # Recompute the independent 8-pixel sample from actual decoded PNG RGB.
        for name in sorted(FRAMES):
            rgb = native_frame_rgb(name, archive["runtime/"+name])
            need(sampled_colors(rgb) == report["observations"][name.removesuffix(".png")+"_sampled_colors"],
                 "sampled frame colors differ: " + name)
    return dict(archive_sha256=expected_digest, source_commit=expected_commit,
                source_files=source_count, generated_runner_files=generated_count,
                apk_sha256_receipt=apk_sha, apk_bytes_included=False,
                device_api=33, device_abi="x86_64", report=report)

if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--source", type=Path, required=True)
    p.add_argument("--commit", required=True)
    p.add_argument("--sha", required=True)
    a = p.parse_args()
    print(json.dumps(audit_archive(a.archive, a.sha, a.source.resolve(), a.commit), sort_keys=True))
    print("PASS exact M03 Android tactical archive: source, generated runner, device, raster and report replay")
