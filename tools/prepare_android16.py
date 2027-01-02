#!/usr/bin/env python3
"""Prepare the Godot 4.3 Gradle project for Android 16 (API 36), 16 KB pages.

`project` unpacks the official android_source.zip into android/build, moves it
to API 36 and, when asked, replaces the ARM64 libraries by the ones rebuilt
with NDK r28. With --guard-only the Android version stays as Godot ships it and
only the protection of the return to the game is added. `preset` writes the
export preset of one variant. Both change only the checkout they are given, and
neither holds a signing key.
"""
import argparse
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET
import zipfile

from prepare_android_api36_lab import checked_entries, config, need, replace_aar, replace_once, sha, wrapper
from verify_android_native_elf import verify_load_segments

LIBRARIES = ("libgodot_android.so", "libc++_shared.so")
PAGE = 16384
PACKAGE = "com.edwinrodri12.tarvoka"
# The trial APK installs next to the normal one and does not touch its saves.
VARIANTS = {
    "apk": {"package": PACKAGE + ".android16", "name": "TARVOKA Android 16", "format": "0",
            "signed": "true", "arch": "arm64-v8a"},
    "aab": {"package": PACKAGE, "name": "TARVOKA", "format": "1", "signed": "false", "arch": "arm64-v8a"},
    "emulator": {"package": PACKAGE + ".android16", "name": "TARVOKA Android 16", "format": "0",
                 "signed": "true", "arch": "x86_64"},
}
ANDROID = "{http://schemas.android.com/apk/res/android}"


def back_manifest(text):
    """With API 36 Android no longer calls onBackPressed: use its dispatcher."""
    root = ET.fromstring(text)
    need("enableOnBackInvokedCallback" not in text, "Unexpected existing Back override")
    acts = [e for e in root.iter("activity") if e.get(ANDROID + "name") == ".GodotApp"]
    need(len(acts) == 1, "Unexpected Godot activity")
    return replace_once(text, r'^([ \t]*)android:name="\.GodotApp"[ \t]*$',
                        '            android:name=".GodotApp"\n            android:enableOnBackInvokedCallback="true"')


def back_activity(text):
    need("OnBackPressedCallback" not in text, "Unexpected existing Back bridge")
    text = replace_once(text, r"^import android\.os\.Bundle;$",
                        "import android.os.Build;\nimport android.os.Bundle;\nimport androidx.activity.OnBackPressedCallback;")
    return replace_once(text, r"^[ \t]*super\.onCreate\(savedInstanceState\);$", """\t\tsuper.onCreate(savedInstanceState);
\t\tif (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
\t\t\tgetOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
\t\t\t\t@Override
\t\t\t\tpublic void handleOnBackPressed() {
\t\t\t\t\tGodotApp.super.onBackPressed();
\t\t\t\t}
\t\t\t});
\t\t}""")


def surface_activity(text):
    """Godot 4.3 may come back black from the background: see SurfaceGuard.java."""
    need("onResume" not in text and "SurfaceGuard" not in text, "Unexpected existing resume override")
    return replace_once(text, r"^\}[ \t]*$", """
\t@Override
\tpublic void onResume() {
\t\tsuper.onResume();
\t\tSurfaceGuard.watch(getWindow().getDecorView());
\t}
}""")


def preset(text, variant):
    v = VARIANTS[variant]
    need(text.count("[preset.0]") == 1 and not re.search(r"^\[preset\.[1-9]", text, re.M), "Expected one Android preset")
    need(not re.search(r"^keystore/.*=.+", text, re.M), "Unexpected signing credentials in preset")
    need(not re.search(r"^gradle_build/(min_sdk|target_sdk)=", text, re.M), "Unexpected explicit SDK override")
    values = {
        "gradle_build/use_gradle_build": "true",
        "gradle_build/export_format": v["format"],
        "package/signed": v["signed"],
        "package/unique_name": '"' + v["package"] + '"',
        "package/name": '"' + v["name"] + '"',
    }
    for arch in ("armeabi-v7a", "arm64-v8a", "x86", "x86_64"):
        values["architectures/" + arch] = "true" if arch == v["arch"] else "false"
    for key, value in values.items():
        text = replace_once(text, "^" + re.escape(key) + "=.*$", key + "=" + value)
    return text.rstrip() + '\ngradle_build/min_sdk="21"\ngradle_build/target_sdk="36"\n'


def aligned(path):
    with path.open("rb") as f:
        need(verify_load_segments(f, path.stat().st_size) >= PAGE, "Not aligned to 16 KB: " + str(path))
    return path.read_bytes()


def project(root, template, natives, guard_only=False):
    build = root / "android" / "build"
    need(not (root / "android").exists(), "Refusing existing Android project")
    # Everything is read and checked before the first file is written.
    libraries = {kind: {n: aligned(folder / n) for n in LIBRARIES} for kind, folder in natives.items()}
    build.mkdir(parents=True)
    with zipfile.ZipFile(template) as z:
        for i in checked_entries(z):
            if not i.is_dir():
                target = build / i.filename
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(z.read(i))
    changes = [("src/com/godot/game/GodotApp.java", surface_activity)]
    if not guard_only:
        changes += [("config.gradle", config), ("gradle/wrapper/gradle-wrapper.properties", wrapper),
                    ("AndroidManifest.xml", back_manifest), ("src/com/godot/game/GodotApp.java", back_activity)]
    for name, change in changes:
        path = build / name
        path.write_text(change(path.read_text(encoding="utf-8")), encoding="utf-8")
    guard = "SurfaceGuard.java"
    (build / "src/com/godot/game" / guard).write_bytes((Path(__file__).resolve().parent / "android" / guard).read_bytes())
    (build / "gradlew").chmod(0o755)
    (build / ".gdignore").write_text("")
    (build.parent / ".build_version").write_text("4.3.stable\n")
    if guard_only:
        return {"guard_only": True}
    changed = {}
    for kind, native in libraries.items():
        changed[kind] = replace_aar(build / f"libs/{kind}/godot-lib.template_{kind}.aar", native)
    return {"target_sdk": 36, "min_sdk": 21, "replaced": changed,
            "native_sha256": {kind: {n: sha(d) for n, d in native.items()} for kind, native in libraries.items()}}


def main():
    a = argparse.ArgumentParser(description=__doc__)
    sub = a.add_subparsers(dest="order", required=True)
    p = sub.add_parser("project")
    p.add_argument("--root", type=Path, required=True)
    p.add_argument("--template", type=Path, required=True)
    p.add_argument("--guard-only", action="store_true")
    p.add_argument("--debug-libraries", type=Path)
    p.add_argument("--release-libraries", type=Path)
    p.add_argument("--out", type=Path, required=True)
    q = sub.add_parser("preset")
    q.add_argument("--source", type=Path, required=True)
    q.add_argument("--variant", choices=sorted(VARIANTS), required=True)
    q.add_argument("--out", type=Path, required=True)
    args = a.parse_args()
    try:
        if args.order == "preset":
            args.out.write_text(preset(args.source.read_text(encoding="utf-8"), args.variant), encoding="utf-8")
            return
        natives = {k: v for k, v in (("debug", args.debug_libraries), ("release", args.release_libraries)) if v}
        need(not (args.guard_only and natives), "--guard-only keeps the libraries of Godot")
        args.out.write_text(json.dumps(project(args.root, args.template, natives, args.guard_only), indent=2) + "\n", encoding="utf-8")
    except (OSError, ValueError, zipfile.BadZipFile) as e:
        a.exit(1, "Android 16 preparation failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()