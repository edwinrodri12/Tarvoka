#!/usr/bin/env python3
"""Prepare x86_64 API36 emulator-only experiment, reusing certified patch helpers.

No ARM64 library replacement or 16KiB claim. No production credentials.
"""
import argparse
import json
from pathlib import Path
import zipfile

from prepare_android_api36_lab import checked_entries, config, need, preset, replace_once, sha, wrapper

PACKAGE = "com.edwinrodri12.tarvoka.playableqa"


def x86_preset(original):
    s = preset(original)
    for old, new in (
        ('gradle_build/export_format=1', 'gradle_build/export_format=0'),
        ('package/unique_name="com.edwinrodri12.tarvoka.api36lab"', 'package/unique_name="' + PACKAGE + '"'),
        ('package/name="TARVOKA API36 LAB"', 'package/name="TARVOKA Playable QA"'),
        ('export_path="build/TARVOKA-api36-lab.aab"', 'export_path="build/TARVOKA-playable-emulator-qa.apk"'),
        ('architectures/arm64-v8a=true', 'architectures/arm64-v8a=false'),
        ('architectures/x86_64=false', 'architectures/x86_64=true'),
    ):
        import re
        s = replace_once(s, "^" + re.escape(old) + "$", new)
    return s


def prepare(project, template):
    b = project / "android" / "build"
    need(not b.parent.exists(), "Refusing existing Android project")
    p = project / "export_presets.cfg"
    s = x86_preset(p.read_text())
    b.mkdir(parents=True)
    with zipfile.ZipFile(template) as z:
        for i in checked_entries(z):
            if i.is_dir():
                continue
            q = b / i.filename
            q.parent.mkdir(parents=True, exist_ok=True)
            q.write_bytes(z.read(i))
    for n, fn in (("config.gradle", config), ("gradle/wrapper/gradle-wrapper.properties", wrapper)):
        q = b / n
        q.write_text(fn(q.read_text()))
    (b / "gradlew").chmod(0o755)
    (b / ".gdignore").write_text("")
    (b.parent / ".build_version").write_text("4.3.stable\n")
    with zipfile.ZipFile(b / "libs/debug/godot-lib.template_debug.aar") as z:
        names = {i.filename for i in checked_entries(z)}
        expected = {"jni/x86_64/libgodot_android.so", "jni/x86_64/libc++_shared.so"}
        need({n for n in names if n.startswith("jni/x86_64/") and n.endswith(".so")} == expected,
             "Unexpected stock x86_64 library inventory")
        native = {"lib/" + n.removeprefix("jni/"): sha(z.read(n)) for n in sorted(expected)}
    p.write_text(s)
    return {"scope": "api36_x86_behavior_only", "package": PACKAGE, "target_sdk": 36,
            "native": native, "arm64_certified": False, "production_approved": False}


def verify(apk, receipt):
    r = json.loads(receipt.read_text())
    need(r.get("package") == PACKAGE and r.get("target_sdk") == 36, "Wrong experiment receipt")
    expected = r["native"]
    need(set(expected) == {"lib/x86_64/libgodot_android.so", "lib/x86_64/libc++_shared.so"},
         "Wrong native receipt")
    with zipfile.ZipFile(apk) as z:
        names = {i.filename for i in checked_entries(z)}
        actual = {n for n in names if n.startswith("lib/") and n.endswith(".so")}
        need(actual == set(expected), "Unexpected APK native library inventory")
        need(all(sha(z.read(n)) == expected[n] for n in actual), "Stock native payload changed")
        need(z.testzip() is None, "APK CRC failed")
    print("PASS exact stock x86_64 payload; not ARM64 or 16KiB certification")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("prepare")
    for key in ("project", "template", "out"):
        a.add_argument("--" + key, required=True, type=Path)
    a = sub.add_parser("verify")
    a.add_argument("--apk", required=True, type=Path)
    a.add_argument("--receipt", required=True, type=Path)
    a = p.parse_args()
    try:
        if a.cmd == "prepare":
            need(not a.out.exists(), "Receipt must be new")
            result = prepare(a.project, a.template)
            with a.out.open("x", encoding="utf-8") as f:
                json.dump(result, f, indent=2)
                f.write("\n")
        else:
            verify(a.apk, a.receipt)
    except (OSError, ValueError, zipfile.BadZipFile) as e:
        p.exit(1, "API36 x86 behavior experiment failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
