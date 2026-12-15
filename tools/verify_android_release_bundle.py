#!/usr/bin/env python3
"""Fail-closed static Android App Bundle preflight (ARM64 TARVOKA).
Not a runtime, signature-ownership, or Play approval certificate.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

from verify_android_native_elf import verify_load_segments, require

ANDROID = "{http://schemas.android.com/apk/res/android}"
PACKAGE = "com.edwinrodri12.tarvoka"
PAGE = 16384
MIN_TARGET = 36
NATIVE = re.compile(r"([^/]+)/lib/arm64-v8a/([^/]+\.so)")


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inspect_bundle(path):
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        names = {item.filename for item in entries}
        require(len(entries) == len(names), "Duplicate AAB ZIP paths")
        require("BundleConfig.pb" in names and
                "base/manifest/AndroidManifest.xml" in names,
                "Missing AAB configuration or base manifest")
        libraries = {}
        for item in entries:
            if not item.filename.endswith(".so"):
                continue
            # Check every .so, including unexpected ABIs or hidden copies.
            match = NATIVE.fullmatch(item.filename)
            require(match is not None, "Unexpected native path: " + item.filename)
            with archive.open(item) as stream:
                alignment = verify_load_segments(stream, item.file_size)
            require(alignment >= PAGE,
                    f"{item.filename}: ELF alignment {alignment} < {PAGE}")
            libraries[item.filename] = {"alignment": alignment,
                                        "bytes": item.file_size}
        require("base/lib/arm64-v8a/libgodot_android.so" in libraries,
                "Missing base Godot ARM64 runtime")
        require("base/lib/arm64-v8a/libc++_shared.so" in libraries,
                "Missing expected C++ runtime")
        require(archive.testzip() is None, "AAB ZIP CRC failure")
        return dict(sorted(libraries.items()))


def inspect_manifest(xml, min_target=MIN_TARGET):
    root = ET.fromstring(xml)
    require(root.tag == "manifest" and root.get("package") == PACKAGE,
            "Unexpected Android package")
    sdk = root.findall("uses-sdk")
    require(len(sdk) == 1, "Expected exactly one uses-sdk element")
    target = int(sdk[0].get(ANDROID + "targetSdkVersion", "0"))
    minimum = int(sdk[0].get(ANDROID + "minSdkVersion", "0"))
    version = int(root.get(ANDROID + "versionCode", "0"))
    require(target >= min_target and 0 < minimum <= target,
            f"Invalid SDK range: min={minimum}, target={target}")
    require(version > 0, "Invalid version code")
    app = root.findall("application")
    require(len(app) == 1, "Expected exactly one application")
    require(app[0].get(ANDROID + "debuggable", "false") == "false",
            "Debuggable application is not a release candidate")
    require(app[0].get(ANDROID + "testOnly", "false") == "false",
            "Test-only application is not a release candidate")
    permissions = sorted({child.get(ANDROID + "name", "") for child in root
                          if child.tag.startswith("uses-permission")})
    require("" not in permissions, "Unnamed permission")
    return {"package": PACKAGE, "target_sdk": target, "min_sdk": minimum,
            "version_code": version, "permissions": permissions}


def inspect_config(config):
    # Bundletool prints a protobuf text/JSON representation. Require the
    # actual enum, never infer alignment from compressed bundle ZIP entries.
    values = re.findall(r'\bPAGE_ALIGNMENT_[A-Z0-9]+\b', config)
    require(values and set(values) == {"PAGE_ALIGNMENT_16K"},
            "Bundle config does not uniquely request PAGE_ALIGNMENT_16K")


def bundletool(jar, *args):
    proc = subprocess.run(["java", "-jar", str(jar), *args], check=True,
                          capture_output=True, text=True, timeout=300)
    return proc.stdout


def preflight(path, jar):
    before = sha256(path)
    native = inspect_bundle(path)
    bundletool(jar, "validate", "--bundle=" + str(path))
    manifest = inspect_manifest(bundletool(jar, "dump", "manifest",
                                          "--bundle=" + str(path), "--module=base"))
    inspect_config(bundletool(jar, "dump", "config", "--bundle=" + str(path)))
    require(sha256(path) == before, "Bundle changed during inspection")
    return {"scope": "static_aab_preflight", "sha256": before,
            "bytes": path.stat().st_size, "manifest": manifest,
            "native": native, "bundle_alignment": PAGE,
            "physical_validation": False, "commercial_signature_verified": False,
            "play_approval": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("bundle", type=Path)
    p.add_argument("--bundletool", type=Path, required=True)
    p.add_argument("--receipt", type=Path, required=True)
    a = p.parse_args()
    try:
        require(a.bundle.is_file() and a.bundletool.is_file(), "Missing input")
        require(a.receipt.resolve() not in (a.bundle.resolve(), a.bundletool.resolve()),
                "Receipt cannot overwrite an input")
        require(not a.receipt.exists(), "Receipt already exists; use a fresh path")
        report = preflight(a.bundle.resolve(), a.bundletool.resolve())
        with a.receipt.open("x", encoding="utf-8") as stream:
            json.dump(report, stream, indent=2, sort_keys=True)
            stream.write("\n")
    except (OSError, ValueError, RuntimeError, ET.ParseError, EOFError,
            zipfile.BadZipFile, subprocess.SubprocessError) as exc:
        print("AAB static preflight FAILED: " + str(exc), file=sys.stderr)
        return 1
    print("PASS static AAB preflight; split APK, signer and device gates remain")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
