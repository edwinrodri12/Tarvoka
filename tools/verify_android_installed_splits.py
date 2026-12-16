#!/usr/bin/env python3
"""Read-only proof of exact APK bytes on one explicitly selected Android device.
No install, uninstall, launch, app-data access, serial or device path in receipt.
"""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

from verify_android_release_bundle import MIN_TARGET, PACKAGE, sha256
from verify_android_native_elf import require

DIGEST = re.compile(r"[0-9a-f]{64}")
APK_PATH = re.compile(r"/data/app/[A-Za-z0-9_./~+=-]+\.apk")
SERIAL = re.compile(r"[A-Za-z0-9_.:\[\]-]{1,200}")


def digest(value):
    require(isinstance(value, str) and DIGEST.fullmatch(value) is not None,
            "Invalid receipt digest")
    return value


def expected_hashes(receipt):
    require(isinstance(receipt, dict) and receipt.get("scope") == "static_arm64_split_set",
            "Expected static ARM64 split receipt")
    require(receipt.get("package") == PACKAGE and receipt.get("native_inventory_matches_aab") is True,
            "Wrong package or unverified native inventory")
    version, target = receipt.get("version_code"), receipt.get("target_sdk")
    require(type(version) is int and version > 0 and type(target) is int and target >= MIN_TARGET,
            "Invalid receipt version/target")
    digest(receipt.get("aab_sha256"))
    digest(receipt.get("signer_sha256"))
    entries = receipt.get("apks")
    require(isinstance(entries, list) and bool(entries), "Missing expected APKs")
    names, hashes = set(), set()
    for entry in entries:
        require(isinstance(entry, dict), "Invalid APK entry")
        name = entry.get("split")
        require(isinstance(name, str) and name not in names, "Duplicate or invalid split identifier")
        names.add(name)
        h = digest(entry.get("sha256"))
        require(h not in hashes, "Duplicate expected APK digest")
        hashes.add(h)
    require("" in names, "Missing expected base APK")
    return Counter(hashes), version, target


def parse_paths(raw):
    paths = []
    for row in raw.splitlines():
        require(row.startswith("package:"), "Unexpected pm path output")
        path = row.removeprefix("package:")
        require(APK_PATH.fullmatch(path) is not None and
                all(p not in ("", ".", "..") for p in path.split("/")[1:]),
                "Unexpected installed APK path")
        paths.append(path)
    require(paths and len(paths) == len(set(paths)), "Missing or duplicate installed APK paths")
    return sorted(paths)


def parse_hash(raw, path):
    # toybox sha256sum prints exactly the digest and the requested path.
    rows = raw.splitlines()
    require(len(rows) == 1, "Unexpected APK hash output")
    m = re.fullmatch(r"([0-9a-f]{64})[ \t]+\*?" + re.escape(path), rows[0])
    require(m is not None, "APK hash output does not match requested file")
    return m[1]


def capture(receipt, adb, serial, user, page_size):
    require(isinstance(serial, str) and SERIAL.fullmatch(serial) is not None,
            "Invalid explicit ADB device selector")
    require(type(user) is int and 0 <= user <= 2147483647, "Invalid Android user")
    require(page_size in (4096, 16384), "Invalid expected page size")
    expected, version, target = expected_hashes(receipt)

    def run(*args):
        return subprocess.run([str(adb), "-s", serial, *args], check=True,
                              capture_output=True, text=True, timeout=120).stdout.strip()

    def device():
        require(run("get-state") == "device", "ADB device is not authorized/online")
        sdk = int(run("shell", "getprop", "ro.build.version.sdk"))
        page = int(run("shell", "getconf", "PAGE_SIZE"))
        abis = run("shell", "getprop", "ro.product.cpu.abilist").split(",")
        require(sdk > 0 and page == page_size and "arm64-v8a" in abis,
                "Device SDK, ABI or page size does not meet requested profile")
        return sdk, page

    def paths():
        return parse_paths(run("shell", "pm", "path", "--user", str(user), PACKAGE))

    def hashes(files):
        return Counter(parse_hash(run("shell", "sha256sum", path), path) for path in files)

    sdk, page = device()
    files = paths()
    require(len(files) == sum(expected.values()), "Installed APK count differs from expected set")
    require(hashes(files) == expected, "Installed APK bytes differ from expected set")
    require(paths() == files, "Installed APK paths changed during audit")
    # Recheck to catch a replacement within the same directory during collection.
    require(hashes(files) == expected and paths() == files and device() == (sdk, page),
            "Installed APK bytes or device profile changed during audit")
    return {"scope": "installed_arm64_split_bytes", "package": PACKAGE,
            "aab_sha256": receipt["aab_sha256"], "expected_signer_sha256": receipt["signer_sha256"],
            "version_code_from_audited_bytes": version, "target_sdk_from_audited_bytes": target,
            "device_sdk": sdk, "page_size": page, "apk_sha256": sorted(expected.elements()),
            "installed_bytes_match": True, "runtime_validation": False,
            "hardware_identity_verified": False, "play_approval": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--split-receipt", type=Path, required=True)
    p.add_argument("--adb", type=Path, required=True)
    p.add_argument("--serial", required=True)
    p.add_argument("--user", type=int, default=0)
    p.add_argument("--expected-page-size", type=int, choices=[4096, 16384], required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    try:
        require(not a.out.exists() and a.out.resolve() not in {a.split_receipt.resolve(), a.adb.resolve()},
                "Refusing receipt overwrite")
        raw = a.split_receipt.read_bytes()
        report = capture(json.loads(raw), a.adb, a.serial, a.user, a.expected_page_size)
        report["split_receipt_sha256"] = hashlib.sha256(raw).hexdigest()
        require(sha256(a.split_receipt) == report["split_receipt_sha256"], "Split receipt changed")
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2, sort_keys=True)
            f.write("\n")
    except subprocess.SubprocessError:
        print("Installed APK audit FAILED: ADB command failed or timed out", file=sys.stderr)
        return 1
    except (OSError, ValueError, TypeError, AttributeError) as exc:
        # Do not print arbitrary ADB output (serial/path) from integer or JSON parsing.
        print("Installed APK audit FAILED: invalid input, evidence or device profile", file=sys.stderr)
        return 1
    print("PASS exact installed split bytes; launch and physical gameplay remain unverified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
