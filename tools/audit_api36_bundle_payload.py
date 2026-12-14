#!/usr/bin/env python3
"""Audit exact payload across explicit AAB signing and universal APK packaging.
Jarsigner and apksigner must independently verify signatures; this is byte
identity and manifest coverage, not cryptographic signature or device QA.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import zipfile

from prepare_android_api36_lab import NATIVE, checked_entries, need

SIGNATURE = {"META-INF/MANIFEST.MF", "META-INF/TARVOKA.SF", "META-INF/TARVOKA.RSA"}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def manifest_digests(data):
    # JAR headers are folded in bytes, including possible UTF-8 sequences.
    lines = []
    for line in data.splitlines():
        if line.startswith(b" "):
            need(lines and lines[-1], "Invalid manifest continuation")
            lines[-1] += line[1:]
        else:
            lines.append(line)
    sections = []
    current = {}
    for line in lines + [b""]:
        if not line:
            if current:
                sections.append(current)
                current = {}
            continue
        key, sep, value = line.partition(b": ")
        need(bool(sep) and key not in current, "Malformed or duplicate manifest header")
        current[key] = value
    need(sections and sections[0].get(b"Manifest-Version") == b"1.0"
         and b"Name" not in sections[0], "Invalid JAR manifest main section")
    result = {}
    for section in sections[1:]:
        need(set(section) == {b"Name", b"SHA-256-Digest"}, "Unexpected manifest entry headers")
        name = section[b"Name"].decode("utf-8")
        value = base64.b64decode(section[b"SHA-256-Digest"], validate=True)
        need(name not in result and len(value) == 32, "Invalid or duplicate manifest entry")
        result[name] = value.hex()
    return result


def inventory(z):
    return {i.filename: digest(z.read(i)) for i in checked_entries(z) if not i.is_dir()}


def check_native(payload, prefix, native=NATIVE):
    expected = {prefix + "arm64-v8a/" + name: value for name, value in native.items()}
    actual = {name: value for name, value in payload.items()
              if re.search(r"(?:^|/)lib/[^/]+/[^/]+\.so$", name)}
    need(actual == expected, "Packaged native library inventory or SHA256 differs from audited inputs")
    return expected


def audit(unsigned, signed, apk=None, native=NATIVE):
    with zipfile.ZipFile(unsigned) as z:
        original = inventory(z)
    need(not any(n.startswith("META-INF/") for n in original), "Expected unsigned original AAB")
    libraries = check_native(original, "base/lib/", native)
    need("BundleConfig.pb" in original and "base/manifest/AndroidManifest.xml" in original
         and "installTime/manifest/AndroidManifest.xml" in original, "Missing expected bundle modules")
    with zipfile.ZipFile(signed) as z:
        sealed = inventory(z)
        need(set(sealed) == set(original) | SIGNATURE, "Unexpected signed AAB inventory")
        need(all(sealed[n] == v for n, v in original.items()), "Signing changed original AAB payload")
        need(manifest_digests(z.read("META-INF/MANIFEST.MF")) == original,
             "JAR manifest does not cover exact original payload")
    report = {"scope": "payload_identity_only_not_signature_or_runtime_certification",
              "bundle_payload_entries": len(original), "signature_entries": sorted(SIGNATURE),
              "manifest_entries": len(original), "native_sha256": libraries,
              "signed_payload_identical": True, "universal_verified": False}
    if apk is not None:
        with zipfile.ZipFile(apk) as z:
            final = inventory(z)
        check_native(final, "lib/", native)
        # Match all Godot assets from the install-time pack. No fallback to
        # the bundle itself if the generated standalone APK omits them.
        assets = {n.removeprefix("installTime/"): v for n, v in original.items()
                  if n.startswith("installTime/assets/")}
        need(assets, "Install-time Godot asset pack empty")
        missing = sorted(n for n in assets if n not in final)
        changed = sorted(n for n, v in assets.items() if n in final and final[n] != v)
        need(not missing and not changed,
             "Universal APK lost/changed install-time assets: " + str({"missing": missing[:10], "changed": changed[:10]}))
        report.update(universal_verified=True, install_time_assets_verified=len(assets),
                      universal_entries=len(final))
    return report


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--unsigned", type=Path, required=True)
    p.add_argument("--signed", type=Path, required=True)
    p.add_argument("--apk", type=Path)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    try:
        result = audit(a.unsigned, a.signed, a.apk)
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(result, f, indent=2)
            f.write("\n")
        print("PASS exact AAB payload and native identity" + ("; universal install-time assets preserved" if a.apk else ""))
    except (OSError, ValueError, zipfile.BadZipFile) as e:
        p.exit(1, "Bundle payload audit failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
