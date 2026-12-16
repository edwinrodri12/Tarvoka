#!/usr/bin/env python3
"""Create a disposable Godot Android Gradle preset without editing the source.
Use only in an isolated worktree with matching engine/export templates.
"""
import argparse
from pathlib import Path
import re
import sys

PACKAGE = 'com.edwinrodri12.tarvoka'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def generate(source, *, target, minimum, version, format):
    require(target >= 36 and 21 <= minimum <= target, "Invalid SDK range")
    require(0 < version <= 2100000000, "Invalid version code")
    require(format in ("apk", "aab"), "Invalid export format")
    # Fail rather than silently changing a future multi-preset configuration.
    require(re.findall(r"(?m)^\[([^\]]+)\]\s*$", source) ==
            ["preset.0", "preset.0.options"], "Expected one source Android preset")
    before, options = source.split("[preset.0.options]", 1)
    require(re.search(r'(?m)^platform="Android"$', before) is not None,
            "Source preset is not Android")
    require(re.search(r'(?m)^package/unique_name="' + re.escape(PACKAGE) + r'"$',
                      options) is not None, "Unexpected package identity")
    require(re.search(r"(?m)^architectures/arm64-v8a=true$", options) is not None,
            "Source lacks ARM64")
    for line in options.splitlines():
        if line.startswith("keystore/"):
            require(line.endswith('=""'), "Do not copy signing credentials")
    match = re.findall(r"(?m)^version/code=(\d+)$", options)
    require(len(match) == 1 and version > int(match[0]),
            "Candidate version code must exceed source")

    def replace(text, key, value, optional=False):
        pattern = r"(?m)^" + re.escape(key) + r"=.*$"
        found = re.findall(pattern, text)
        require(len(found) == 1 or (optional and not found),
                "Missing or duplicate preset key: " + key)
        if found:
            return re.sub(pattern, lambda _: key + "=" + value, text)
        return text.rstrip() + "\n" + key + "=" + value + "\n"

    for key, value in {
        "name": '"Android Release Experiment"',
        "runnable": "false",
        "export_path": '"build/TARVOKA-experiment.' + format + '"',
    }.items():
        before = replace(before, key, value)
    for key, value in {
        "custom_template/debug": '""',
        "custom_template/release": '""',
        "gradle_build/use_gradle_build": "true",
        "gradle_build/gradle_build_directory": '""',
        "gradle_build/android_source_template": '""',
        "gradle_build/compress_native_libraries": "false",
        "gradle_build/export_format": "1" if format == "aab" else "0",
        "gradle_build/target_sdk": '"' + str(target) + '"',
        "gradle_build/min_sdk": '"' + str(minimum) + '"',
        "version/code": str(version),
        "package/signed": "true",
    }.items():
        options = replace(options, key, value,
                          optional=key in ("gradle_build/target_sdk", "gradle_build/min_sdk"))
    return before + "[preset.0.options]" + options


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--target-sdk", type=int, default=36)
    p.add_argument("--min-sdk", type=int, required=True)
    p.add_argument("--version-code", type=int, required=True)
    p.add_argument("--format", choices=["apk", "aab"], default="aab")
    a = p.parse_args()
    try:
        require(a.source.resolve() != a.out.resolve(), "Refusing source overwrite")
        rendered = generate(a.source.read_text(encoding="utf-8"),
                            target=a.target_sdk, minimum=a.min_sdk,
                            version=a.version_code, format=a.format)
        with a.out.open("x", encoding="utf-8") as stream:
            stream.write(rendered)
    except (OSError, ValueError) as exc:
        print("Experiment preset FAILED: " + str(exc), file=sys.stderr)
        return 1
    print("Prepared candidate preset only; engine, APK and AAB remain unvalidated")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
