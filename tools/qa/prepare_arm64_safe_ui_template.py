#!/usr/bin/env python3
"""Attach the tested safe-insets/Back bridge to a disposable verified release template.

This never alters the native AAR, tracked export preset, or production key.
The caller must authenticate the release-template preparation receipt.
"""
import argparse
import hashlib
import json
import os
import shutil
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from prepare_android_api36_lab import checked_entries, need, sha
from prepare_android_api36_x86 import bridge_manifest, bridge_activity

GODOT_PIN = "c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0"
LIBC_PIN = "77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754"
RELEASE = "libs/release/godot-lib.template_release.aar"
DEBUG = "libs/debug/godot-lib.template_debug.aar"
LIBRARIES = {"libgodot_android.so", "libc++_shared.so"}


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024*1024), b""):
            h.update(block)
    return h.hexdigest()


def prepare(project, template, receipt, out, installer):
    project, template, out = map(Path, (project, template, out))
    project = project.resolve(strict=True)
    template = template.resolve(strict=True)
    out = out.resolve(strict=True)
    android = project/"android"
    build = android/"build"
    need(not android.exists() and not android.is_symlink(), "Refusing existing Android project")
    need(not os.path.lexists(out/"safe-insets.json"), "Refusing existing adapter receipt")
    need(out.is_dir() and project not in out.parents and out != project, "Evidence must be outside game")
    need(isinstance(receipt,dict) and receipt.get("status") == "PASS" and digest(template) == receipt.get("prepared_sha256"),
         "Wrong prepared release template")
    pins = receipt.get("native_pins", {})
    need(pins == {"libgodot_android.so":GODOT_PIN,"libc++_shared.so":LIBC_PIN},
         "Wrong independently built ARM64 release pin")
    with zipfile.ZipFile(template) as archive:
        entries = checked_entries(archive)
        names = {i.filename for i in entries}
        required = {RELEASE, DEBUG, "config.gradle", "gradlew", "AndroidManifest.xml", "src/com/godot/game/GodotApp.java"}
        need(required <= names, "Missing prepared template member")
        # Exclusively claim the disposable directory before any writes.
        android.mkdir()
        adapter = None
        try:
            build.mkdir()
            for item in entries:
                if item.is_dir():
                    continue
                target = build/item.filename
                target.parent.mkdir(parents=True, exist_ok=True)
                with archive.open(item) as source, target.open("xb") as dest:
                    shutil.copyfileobj(source, dest, 1024*1024)
            before = {name:digest(build/name) for name in (RELEASE, DEBUG)}
            with zipfile.ZipFile(build/RELEASE) as aar:
                libs = {i.filename for i in checked_entries(aar)
                        if i.filename.startswith("jni/arm64-v8a/") and i.filename.endswith(".so")}
                need(libs == {"jni/arm64-v8a/"+n for n in pins}, "Unexpected release native inventory")
                need(all(sha(aar.read("jni/arm64-v8a/"+n)) == pin for n,pin in pins.items()),
                     "Prepared ARM64 native bytes differ")
            manifest = build/"AndroidManifest.xml"
            activity = build/"src/com/godot/game/GodotApp.java"
            original_manifest, original_activity = manifest.read_bytes(), activity.read_bytes()
            manifest.write_bytes(bridge_manifest(original_manifest))
            activity.write_bytes(bridge_activity(original_activity))
            (build/"gradlew").chmod(0o755)
            (build/".gdignore").write_text("")
            (android/".build_version").write_text("4.3.stable\n")
            adapter = installer(project, out/"safe-insets.json")
            need({name:digest(build/name) for name in before} == before,
                 "Native AAR changed while attaching bridge")
            need(digest(template) == receipt["prepared_sha256"], "Template input changed")
            return {"status":"PASS", "scope":"isolated ARM64 nondebuggable release QA only",
                    "template_sha256":receipt["prepared_sha256"], "native_pins":pins,
                    "aar_sha256":before, "manifest_before":sha(original_manifest),
                    "manifest_after":digest(manifest), "activity_before":sha(original_activity),
                    "activity_after":digest(activity), "adapter":adapter,
                    "production_approved":False, "runtime_certified":False}
        except BaseException:
            # Only remove the exclusively claimed disposable directory.
            shutil.rmtree(android)
            if adapter is not None:
                (out/"safe-insets.json").unlink(missing_ok=True)
            raise


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ("project", "template", "receipt", "out"):
        p.add_argument(name,type=Path)
    a = p.parse_args()
    # Source is owned by the pinned game checkout, not the release tools.
    sys.path.insert(0,str(a.project.resolve()/"tools"))
    from install_android_safe_insets_lab import install
    print(json.dumps(prepare(a.project,a.template,json.loads(a.receipt.read_text()),a.out,install),indent=2))


if __name__ == "__main__":
    main()
