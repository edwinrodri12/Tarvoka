#!/usr/bin/env python3
"""Prepare a disposable Godot 4.3 Gradle debug AAB experiment.

Never creates a production key or changes tracked sources outside the
disposable checkout. Inputs are the official android_source.zip and the
already audited two ARM64 debug libraries. The output is NOT a release.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import zipfile

LAB_ID = "com.edwinrodri12.tarvoka.api36lab"
GRADLE_SHA = "f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6"
NATIVE = {
    "libgodot_android.so": "87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8",
    "libc++_shared.so": "77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754",
}
MIB = 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def checked_entries(z, max_total=1800*MIB):
    entries = z.infolist()
    names = [i.filename for i in entries]
    need(0 < len(entries) <= 30000 and len(names) == len(set(names)), "Duplicate or invalid ZIP inventory")
    need(sum(i.file_size for i in entries) <= max_total, "Oversized ZIP expansion")
    for i in entries:
        n = i.filename.rstrip("/")
        need(n and not n.startswith("/") and "\\" not in n and
             all(p not in ("", ".", "..") for p in n.split("/")) and
             not stat.S_ISLNK(i.external_attr >> 16) and not i.flag_bits & 1 and
             i.file_size <= 512*MIB, "Unsafe ZIP entry: " + i.filename)
    return entries


def replace_once(text, pattern, replacement):
    result, count = re.subn(pattern, lambda _: replacement, text, flags=re.M)
    need(count == 1, "Expected exactly one upstream anchor: " + pattern)
    return result


def config(text):
    for key, old, new in (
        ("androidGradlePlugin", "'8.2.0'", "'8.10.1'"),
        ("compileSdk", "34", "36"),
        ("kotlinVersion", "'1.9.20'", "'2.2.20'"),
        ("targetSdk", "34", "36"),
        ("buildTools", "'34.0.0'", "'36.0.0'"),
        ("ndkVersion", "'23.2.8568313'", "'28.1.13356709'"),
    ):
        text = replace_once(text, r"^[ \t]*" + key + r"\s*:\s*" + re.escape(old) + r",\s*$",
                            "    " + key + ": " + new + ",")
    # Preserve the exact audited native inputs, rather than asking AGP to
    # strip them again. Scope is the disposable debug laboratory only.
    text = replace_once(text,
                        r"(?m)^ext\.shouldNotStrip\s*=\s*\{\s*->\s*\n[ \t]*return isAndroidStudio\(\) \|\| project\.hasProperty\(\"doNotStrip\"\)\s*\n\}",
                        "ext.shouldNotStrip = { ->\n    return true\n}")
    return text


def wrapper(text):
    text = replace_once(text, r"^distributionUrl=.*gradle-8\.2-bin\.zip$",
                        r"distributionUrl=https\://services.gradle.org/distributions/gradle-8.11.1-bin.zip")
    need("distributionSha256Sum" not in text, "Unexpected pre-existing wrapper checksum")
    return text.rstrip() + "\ndistributionSha256Sum=" + GRADLE_SHA + "\n"


def preset(text):
    need(text.count("[preset.0]") == 1 and text.count("[preset.0.options]") == 1
         and not re.search(r"^\[preset\.[1-9]", text, re.M), "Expected one Android preset")
    for key, old, new in (
        ("gradle_build/use_gradle_build", "false", "true"),
        ("gradle_build/export_format", "0", "1"),
        ("gradle_build/compress_native_libraries", "false", "true"),
        # AAB signing is an explicit separate JAR step, not assumed from
        # Godot/Gradle package signing (the first real export was unsigned).
        ("package/signed", "true", "false"),
        ("package/unique_name", '"com.edwinrodri12.tarvoka"', '"' + LAB_ID + '"'),
        ("package/name", '"TARVOKA"', '"TARVOKA API36 LAB"'),
        ("export_path", '"build/TARVOKA-debug.apk"', '"build/TARVOKA-api36-lab.aab"'),
    ):
        text = replace_once(text, "^" + re.escape(key) + "=" + re.escape(old) + "$", key + "=" + new)
    need(not re.search(r"^gradle_build/(min_sdk|target_sdk)=", text, re.M), "Unexpected explicit SDK override")
    need(not re.search(r"^keystore/.*=.+", text, re.M), "Unexpected signing credentials in preset")
    need('architectures/arm64-v8a=true' in text and all(
        "architectures/" + x + "=false" in text for x in ("armeabi-v7a", "x86", "x86_64")), "Expected ARM64-only preset")
    return text.rstrip() + '\ngradle_build/min_sdk="21"\ngradle_build/target_sdk="36"\n'


def replace_aar(aar, native):
    destination = aar.with_suffix(".patched")
    need(not destination.exists(), "Existing AAR patch")
    before = {}
    with zipfile.ZipFile(aar) as src, zipfile.ZipFile(destination, "x") as dst:
        entries = checked_entries(src)
        names = {i.filename for i in entries}
        expected = {"jni/arm64-v8a/" + name for name in native}
        need(expected <= names, "Missing original ARM64 debug AAR libraries")
        for i in entries:
            data = src.read(i)
            before[i.filename] = sha(data)
            replacement = native.get(Path(i.filename).name) if i.filename in expected else None
            dst.writestr(i, replacement if replacement is not None else data)
    with zipfile.ZipFile(destination) as z:
        after = {i.filename: sha(z.read(i)) for i in checked_entries(z)}
    need(set(before) == set(after), "AAR inventory changed")
    need({n for n in before if before[n] != after[n]} == expected, "Unexpected AAR changes")
    need(all(after["jni/arm64-v8a/" + n] == sha(data) for n, data in native.items()), "Native replacement mismatch")
    destination.replace(aar)
    return {"replaced": sorted(expected), "unchanged": len(before)-len(expected)}


def prepare(project, template, native_dir):
    build = project / "android" / "build"
    need(not (project / "android").exists(), "Refusing existing Android project")
    p = project / "export_presets.cfg"
    patched = preset(p.read_text())
    native = {name: (native_dir / name).read_bytes() for name in NATIVE}
    need(all(sha(data) == NATIVE[name] for name, data in native.items()), "Wrong audited native library SHA256")
    build.mkdir(parents=True)
    with zipfile.ZipFile(template) as z:
        entries = checked_entries(z)
        for i in entries:
            if i.is_dir():
                continue
            target = build / i.filename
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(z.read(i))
    for name, fn in (("config.gradle", config), ("gradle/wrapper/gradle-wrapper.properties", wrapper)):
        q = build / name
        q.write_text(fn(q.read_text()))
    (build / "gradlew").chmod(0o755)
    (build / ".gdignore").write_text("")
    (build.parent / ".build_version").write_text("4.3.stable\n")
    aar = build / "libs/debug/godot-lib.template_debug.aar"
    need(aar.is_file(), "Missing original Godot debug AAR")
    evidence = replace_aar(aar, native)
    p.write_text(patched)
    return {"scope": "debug_aab_api36_lab_not_release", "package": LAB_ID, "min_sdk": 21,
            "target_sdk": 36, "agp": "8.10.1", "kotlin": "2.2.20", "gradle": "8.11.1", "ndk": "28.1.13356709",
            "aar": evidence, "native_sha256": NATIVE, "native_strip_disabled": True,
            "bundle_signing": "explicit_disposable_jar_signature_after_export", "production_approved": False}


def main():
    a = argparse.ArgumentParser(description=__doc__)
    for key in ("project", "template", "native-dir", "out"):
        a.add_argument("--" + key, type=Path, required=True)
    args = a.parse_args()
    try:
        need(not args.out.exists(), "Output receipt must be new")
        result = prepare(args.project, args.template, args.native_dir)
        with args.out.open("x", encoding="utf-8") as f:
            json.dump(result, f, indent=2)
            f.write("\n")
    except (OSError, ValueError, zipfile.BadZipFile) as e:
        a.exit(1, "API36 lab preparation failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
