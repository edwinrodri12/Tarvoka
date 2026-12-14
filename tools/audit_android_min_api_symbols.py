#!/usr/bin/env python3
"""Check newly introduced, versioned system imports against pinned NDK stubs.

API 21 name availability and API 23 exact version availability are separate
static checks. Neither asserts Android linker execution or full API coverage.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

from audit_android_native_symbols import CANDIDATE, NAMES, PREFIX, parse_symbols, sha, split_symbol

RECEIPT_SHA = "b05f0cdb633dbe714a2e145adb21b09b741cdf4eb9c80a5915e0cb0641660c9c"
NDK_REVISION = "28.1.13356709"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def readelf(path, *args):
    return subprocess.check_output(["readelf", *args, str(path)], text=True,
                                   env={"LC_ALL": "C", "PATH": "/usr/bin:/bin"})


def version_providers(text):
    providers, library, in_needs = {}, None, False
    for line in text.splitlines():
        if line.startswith("Version needs section"):
            in_needs = True
        elif line.startswith("Version "):
            in_needs = False
        if not in_needs:
            continue
        match = re.search(r"\bFile: (\S+)\s+Cnt:", line)
        if match:
            library = match.group(1)
        match = re.search(r"\bName: (\S+)\s+Flags:.*?\bVersion: (\d+)\s*$", line)
        if match:
            index = int(match.group(2))
            require(library and index > 1 and index not in providers, "Invalid version provider index")
            providers[index] = (library, match.group(1))
    return providers


def bindings(text, providers, wanted, needed):
    result = {}
    for line in text.splitlines():
        cols = line.split()
        if len(cols) < 8 or not re.fullmatch(r"\d+:", cols[0]) or cols[4] != "GLOBAL" or cols[6] != "UND":
            continue
        name = cols[7]
        if name not in wanted:
            continue
        require(name not in result, "Ambiguous new import: " + name)
        require(len(cols) == 9 and re.fullmatch(r"\(\d+\)", cols[8]), "New import lacks version index: " + name)
        idx = int(cols[8][1:-1])
        base, version, _ = split_symbol(name)
        require(idx in providers and version, "Missing version provider: " + name)
        library, declared = providers[idx]
        require(library in needed and declared == version and library not in NAMES and re.fullmatch(r"lib[A-Za-z0-9_+.-]+\.so", library),
                "Unexpected system provider: " + name)
        result[name] = (base, version, library)
    require(set(result) == wanted, "Missing expected new import rows")
    return result


def assess(bound, api21, api23):
    return [{"symbol": name, "provider": library,
             "api21_name_available": any(n == base and default for n, _, default in api21[library]),
             "api23_exact_version_available": any(n == base and v == version for n, v, _ in api23[library])}
            for name, (base, version, library) in sorted(bound.items())]


def inspect(args):
    require(sha(args.apk) == CANDIDATE and sha(args.receipt) == RECEIPT_SHA, "Wrong pinned APK or differential receipt")
    receipt = json.loads(args.receipt.read_text())
    require(receipt["candidate_sha256"] == CANDIDATE and receipt["no_lost_sibling_availability"] is True, "Invalid differential receipt")
    properties = (args.ndk / "source.properties").read_text()
    require(re.search(r"^Pkg\.Revision\s*=\s*" + re.escape(NDK_REVISION) + r"\s*$", properties, re.M), "Wrong NDK revision")
    sysroot = args.ndk / "toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android"
    out, caches = {}, {21: {}, 23: {}}
    with zipfile.ZipFile(args.apk) as z, tempfile.TemporaryDirectory() as temp:
        for library in NAMES:
            wanted = set(receipt["libraries"][library]["new_strong_imports_without_candidate_sibling"])
            p = Path(temp) / library
            p.write_bytes(z.read(PREFIX + library))
            needed = set(re.findall(r"\(NEEDED\).*?\[([^]]+)\]", readelf(p, "-dW")))
            bound = bindings(readelf(p, "--dyn-syms", "--wide"), version_providers(readelf(p, "-VW")), wanted, needed)
            for provider in {v[2] for v in bound.values()}:
                for level, cache in caches.items():
                    if provider not in cache:
                        stub = sysroot / str(level) / provider
                        require(stub.is_file(), "Missing NDK API stub: " + str(stub))
                        cache[provider] = parse_symbols(readelf(stub, "--dyn-syms", "--wide"))["exports"]
            out[library] = assess(bound, caches[21], caches[23])
    rows = [row for values in out.values() for row in values]
    require(len(rows) == 19, "Unexpected new system import count")
    return {"scope": "new_versioned_system_imports_ndk_stub_availability_only", "ndk_revision": NDK_REVISION,
            "apk_sha256": CANDIDATE, "differential_receipt_sha256": RECEIPT_SHA, "libraries": out,
            "new_system_import_count": len(rows),
            "all_api21_names_available": all(x["api21_name_available"] for x in rows),
            "all_api23_exact_versions_available": all(x["api23_exact_version_available"] for x in rows),
            "runtime_certified": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ("apk", "receipt", "ndk", "out"):
        p.add_argument("--" + name, type=Path, required=True)
    args = p.parse_args()
    try:
        require(not args.out.exists() and not args.out.is_symlink(), "Report must be new")
        report = inspect(args)
        with args.out.open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
        if not (report["all_api21_names_available"] and report["all_api23_exact_versions_available"]):
            p.exit(1, "REVIEW: NDK availability check failed; see report\n")
        print("PASS new versioned system imports in pinned NDK stubs; no device claim")
    except (OSError, ValueError, KeyError, RuntimeError, zipfile.BadZipFile, subprocess.CalledProcessError) as e:
        p.exit(2, "NDK symbol audit failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
