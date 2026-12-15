#!/usr/bin/env python3
"""Audit an extracted ARM64 split set against a statically audited base-only AAB.
Does not prove bundletool selection completeness, installation or Play signing.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import zipfile

from verify_android_native_elf import PAGE_SIZE, native_data_offset, require, verify_load_segments
from verify_android_release_bundle import PACKAGE, MIN_TARGET, inspect_bundle, sha256

LIB = re.compile(r"lib/arm64-v8a/[^/]+\.so")
CERT = re.compile(r"Signer #(\d+) certificate SHA-256 digest:\s*([0-9a-fA-F]{64})")


def fingerprint(value):
    require(re.fullmatch(r"[0-9a-fA-F]{64}", value) is not None, "Invalid signer SHA-256")
    return value.lower()


def stream_hash(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        h.update(chunk)
    return h.hexdigest()


def expected_libraries(bundle, receipt):
    require(receipt.get("scope") == "static_aab_preflight", "Wrong AAB receipt scope")
    require(receipt.get("sha256") == sha256(bundle), "AAB receipt hash mismatch")
    require(receipt.get("bundle_alignment") == PAGE_SIZE, "AAB receipt alignment mismatch")
    manifest = receipt.get("manifest", {})
    require(manifest.get("package") == PACKAGE, "AAB receipt package mismatch")
    version, target = manifest.get("version_code"), manifest.get("target_sdk")
    require(type(version) is int and version > 0, "Invalid receipt version")
    require(type(target) is int and target >= MIN_TARGET, "Invalid receipt target SDK")
    actual = inspect_bundle(bundle)
    require(actual == receipt.get("native"), "AAB native inventory differs from receipt")
    hashes = {}
    with zipfile.ZipFile(bundle) as z:
        for name in actual:
            require(name.startswith("base/"), "Dynamic feature native libraries need separate policy")
            with z.open(name) as stream:
                hashes[name.removeprefix("base/")] = stream_hash(stream)
    return hashes, version, target


def inspect_split(path):
    libraries = {}
    with path.open("rb") as raw, zipfile.ZipFile(raw) as z:
        entries = z.infolist()
        names = {i.filename for i in entries}
        require(len(names) == len(entries), "Duplicate APK ZIP paths")
        require("AndroidManifest.xml" in names, "Missing APK manifest")
        for item in entries:
            if not item.filename.endswith(".so"):
                continue
            require(LIB.fullmatch(item.filename) is not None, "Unexpected native path: " + item.filename)
            offset = native_data_offset(raw, item)
            if item.compress_type == zipfile.ZIP_STORED:
                require(offset % PAGE_SIZE == 0, "Unaligned ZIP native data: " + item.filename)
            with z.open(item) as stream:
                alignment = verify_load_segments(stream, item.file_size)
            require(alignment >= PAGE_SIZE, "ELF alignment below 16 KiB: " + item.filename)
            with z.open(item) as stream:
                libraries[item.filename] = stream_hash(stream)
        require(z.testzip() is None, "APK ZIP CRC failure")
    return libraries


def parse_badging(raw):
    lines = [s for s in raw.splitlines() if s.startswith("package: ")]
    require(len(lines) == 1, "Expected one aapt package line")
    pairs = re.findall(r"([A-Za-z][A-Za-z0-9]*)='([^']*)'", lines[0])
    attrs = dict(pairs)
    require(len(attrs) == len(pairs), "Duplicate aapt package attributes")
    require(attrs.get("name") == PACKAGE, "Unexpected split package")
    version = int(attrs.get("versionCode", "0"))
    require(version > 0, "Invalid split version")
    require(not any(s.startswith("application-debuggable") for s in raw.splitlines()), "Debuggable APK")
    targets = re.findall(r"(?m)^targetSdkVersion:'(\d+)'\s*$", raw)
    require(len(targets) <= 1, "Duplicate split target SDK")
    split = attrs.get("split", "")
    require("split" not in attrs or bool(split), "Empty split identifier")
    return split, version, int(targets[0]) if targets else None


def parse_signer(raw):
    rows = [s for s in raw.splitlines() if re.match(r"Signer #\d+ certificate SHA-256 digest:", s)]
    require(len(rows) == 1, "Expected exactly one APK signer fingerprint")
    match = CERT.fullmatch(rows[0].strip())
    require(match is not None and match[1] == "1", "Invalid APK signer fingerprint")
    return fingerprint(match[2])


def command(*args):
    result = subprocess.run([str(a) for a in args], check=True, capture_output=True,
                            text=True, timeout=180)
    return result.stdout


def audit(bundle, receipt, apks, signer, aapt, apksigner, zipalign):
    signer = fingerprint(signer)
    bundle_hash = sha256(bundle)
    expected, version, target = expected_libraries(bundle, receipt)
    require(bool(apks), "No APKs supplied")
    names = set()
    found, reports = {}, []
    for path in apks:
        before = sha256(path)
        require(before not in {r["sha256"] for r in reports}, "Duplicate APK bytes")
        libs = inspect_split(path)
        split, apk_version, apk_target = parse_badging(command(aapt, "dump", "badging", path))
        require(split not in names, "Duplicate split identifier")
        names.add(split)
        require(apk_version == version, "Split version differs from AAB")
        require(apk_target == target or (split and apk_target is None), "Split target SDK mismatch")
        actual_signer = parse_signer(command(apksigner, "verify", "--print-certs", path))
        require(actual_signer == signer, "Unexpected APK signer")
        command(zipalign, "-c", "-P", "16", "4", path)
        for name, digest in libs.items():
            require(name not in found, "Duplicate native library across splits: " + name)
            found[name] = digest
        require(sha256(path) == before, "APK changed during audit")
        reports.append({"file": path.name, "split": split, "sha256": before,
                        "bytes": path.stat().st_size, "native": libs})
    require("" in names, "Missing base APK")
    require(found == expected, "Split native bytes differ from AAB inventory")
    require(sha256(bundle) == bundle_hash, "AAB changed during audit")
    return {"scope": "static_arm64_split_set", "aab_sha256": bundle_hash,
            "package": PACKAGE, "version_code": version, "target_sdk": target,
            "signer_sha256": signer, "apks": reports,
            "native_inventory_matches_aab": True, "selection_complete_verified": False,
            "physical_validation": False, "play_approval": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--bundle", type=Path, required=True)
    p.add_argument("--aab-receipt", type=Path, required=True)
    p.add_argument("--expected-signer", required=True)
    p.add_argument("--aapt", type=Path, required=True)
    p.add_argument("--apksigner", type=Path, required=True)
    p.add_argument("--zipalign", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("apk", type=Path, nargs="+")
    a = p.parse_args()
    try:
        inputs = [a.bundle, a.aab_receipt, a.aapt, a.apksigner, a.zipalign, *a.apk]
        require(not a.out.exists() and a.out.resolve() not in {x.resolve() for x in inputs},
                "Refusing receipt overwrite")
        receipt = json.loads(a.aab_receipt.read_text(encoding="utf-8"))
        require(isinstance(receipt, dict), "Invalid AAB receipt")
        report = audit(a.bundle, receipt, a.apk, a.expected_signer, a.aapt, a.apksigner, a.zipalign)
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2, sort_keys=True)
            f.write("\n")
    except (OSError, ValueError, TypeError, AttributeError, EOFError, RuntimeError,
            subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        print("Split audit FAILED: " + str(exc), file=sys.stderr)
        return 1
    print("PASS static split set; device selection and installation still require evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
