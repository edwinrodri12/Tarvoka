#!/usr/bin/env python3
"""Inspect a signed, isolated ARM64 trial. Optional ADB checks are read-only."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from verify_android_debug_identity import landscape_activity, require, single_signer_fingerprint
from verify_android_native_elf import inspect_apk

PACKAGE = "com.edwinrodri12.tarvoka.playableqa"
ACTIVITY = "com.godot.game.GodotApp"
PERMISSION = "uses-permission: name='android.permission.INTERNET'"


def run(*args):
    return subprocess.run(args, capture_output=True, check=True, text=True, timeout=90).stdout


def manifest(badging, xmltree, *, evolution=False):
    package = PACKAGE + ".evolution" if evolution else PACKAGE
    label = "TARVOKA Evolución" if evolution else "TARVOKA QA"
    rows = re.findall(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging, re.M)
    require(len(rows) == 1 and rows[0][0] == package, "Expected isolated trial package")
    require(re.findall(r"^application-label:'([^']+)'", badging, re.M) == [label], "Wrong trial label")
    require(re.findall(r"^launchable-activity: name='([^']+)'", badging, re.M) == [ACTIVITY], "Wrong launcher")
    require(re.findall(r"^native-code: (.*)$", badging, re.M) == ["'arm64-v8a'"], "Unexpected ABI")
    require(not re.search(r"^\s*application-debuggable", badging, re.M), "Debuggable trial")
    # Only the match between two phones over Wi-Fi asks for anything.
    asked = re.findall(r"^\s*uses-permission.*$", badging, re.M)
    require(all(row.strip() == PERMISSION for row in asked) and len(asked) <= 1, "Unexpected permission")
    require(len(re.findall(r"^\s*E: uses-permission", xmltree, re.M)) == len(asked), "Unexpected manifest permission")
    require(not re.search(r"android:(?:debuggable|testOnly)\([^)]*\)=\(type 0x12\)0x(?:ffffffff|1)\b",
                          xmltree, re.I), "Invalid application flags")
    result = {"package": package, "version_code": int(rows[0][1]), "version_name": rows[0][2],
              "orientation": landscape_activity(xmltree, package, ACTIVITY)}
    for key in ("sdkVersion", "targetSdkVersion"):
        values = re.findall(rf"^{key}:'(\d+)'$", badging, re.M)
        require(len(values) == 1, "Missing or ambiguous SDK")
        result[key] = int(values[0])
    return result


def observe(serial, sha, package=PACKAGE):
    def shell(*args):
        return run("adb", "-s", serial, "shell", *args).strip()

    paths = shell("pm", "path", package).splitlines()
    require(len(paths) == 1 and re.fullmatch(r"package:/data/app/[\w/.~+=-]+/base\.apk", paths[0]),
            "Single installed trial required")
    digest = shell("sha256sum", paths[0].removeprefix("package:")).split()
    require(digest and digest[0] == sha, "Installed APK differs from trial")
    page = shell("getconf", "PAGE_SIZE")
    require(page in ("4096", "16384"), "Unexpected kernel page size")
    pid = shell("pidof", package)
    require(pid.isdecimal() and int(pid) > 0, "Start the trial on the device first")
    activities = shell("dumpsys", "activity", "activities")
    require(any(re.search(r"\b(?:mResumedActivity|topResumedActivity|ResumedActivity)\b", line)
                and f"{package}/{ACTIVITY}" in line.split() for line in activities.splitlines()),
            "Trial is not in the foreground")
    require(shell("pidof", package) == pid, "Process changed during inspection")
    return {"kernel_page_bytes": int(page), "matching_apk_in_foreground": True,
            "scope": "process observation only, no gameplay or native compatibility mode assertion"}


def inspect(apk, sha, serial=None, *, evolution=False):
    with apk.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha256").hexdigest()
    require(actual == sha, "Trial hash mismatch")
    cert = run("apksigner", "verify", "--verbose", "--print-certs", apk)
    for version in (1, 2, 3):
        require(re.search(rf"^Verified using v{version} scheme .*: true$", cert, re.M), "Missing signature")
    run("zipalign", "-c", "4", apk)
    _, errors = inspect_apk(apk)
    require(not errors, str(errors))
    result = manifest(run("aapt", "dump", "badging", apk), run("aapt", "dump", "xmltree", apk, "AndroidManifest.xml"), evolution=evolution)
    result.update(apk_sha256=actual, certificate_sha256=single_signer_fingerprint(cert),
                  page_alignment=16384, device=observe(serial, actual, result["package"]) if serial else None)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--serial", help="Explicit ADB device running the exact APK")
    parser.add_argument("--evolution", action="store_true", help="Require the separate evolution trial package and label")
    args = parser.parse_args()
    try:
        print(json.dumps(inspect(args.apk, args.sha256, args.serial, evolution=args.evolution), indent=2))
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        parser.exit(1, f"Trial verification failed: {exc}\n")
