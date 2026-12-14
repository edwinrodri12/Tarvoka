#!/usr/bin/env python3
"""Resolve pinned template_release imports against real NDK stubs.

Reuses exact previously tested parsers. Compares rows (including weak imports,
declared provider, type, candidate providers and stub digests) with the
debug receipt. No claim of complete ABI equality or device linker execution.
"""
import argparse
import json
from pathlib import Path
import re

from audit_android_native_symbols import NAMES, sha, parse_symbols
from audit_android_min_api_symbols import NDK_REVISION, readelf, version_providers
from audit_android_full_imports import LEVELS, dynamic_imports, resolve, require

RELEASE = {
    "libgodot_android.so": "c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0",
    "libc++_shared.so": "77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754",
}
DEBUG_REPORT = "207f3a381275e3c0b8ae5cfd3a2448ba4e50494e08bf1ddc9b3a39b5bf2363de"
DEBUG_APK = "09f46555239928302dbcf75ced0ba81af98deee2ee479d647084025554f7048e"


def row_key(r):
    return (r["symbol"], r["binding"], r["type"], r["declared_provider"])


def compare(old, new):
    require(set(old) == set(new) == set(NAMES), "Wrong library inventory")
    differences, summaries = [], {}
    for name in NAMES:
        a, b = old[name], new[name]
        if a["needed"] != b["needed"]:
            differences.append({"library": name, "kind": "needed_order_or_inventory"})
        require(set(a["levels"]) == set(b["levels"]) == {str(x) for x in LEVELS}, "Wrong API level inventory")
        summaries[name] = {}
        for level in LEVELS:
            x, y = a["levels"][str(level)], b["levels"][str(level)]
            old_rows, new_rows = x["rows"], y["rows"]
            xrows, yrows = ({row_key(r): r for r in rows} for rows in (old_rows, new_rows))
            require(len(xrows) == len(old_rows) and len(yrows) == len(new_rows), "Duplicate import identity")
            for kind, keys in (("added", yrows.keys()-xrows.keys()), ("removed", xrows.keys()-yrows.keys())):
                for k in sorted(keys, key=repr):
                    differences.append({"library": name, "api": level, "kind": kind, "row": list(k)})
            for k in sorted(xrows.keys() & yrows.keys(), key=repr):
                if xrows[k] != yrows[k]:
                    differences.append({"library": name, "api": level, "kind": "availability_changed", "row": list(k)})
            if x["stub_sha256"] != y["stub_sha256"]:
                differences.append({"library": name, "api": level, "kind": "stub_identity_changed"})
            strong = [r for r in new_rows if r["binding"] == "GLOBAL"]
            weak = [r for r in new_rows if r["binding"] == "WEAK"]
            missing = [r["symbol"] for r in strong if not r["available_providers"]]
            require(y["strong_count"] == len(strong) and y["weak_count"] == len(weak)
                    and y["missing_strong"] == missing and len(strong)+len(weak) == len(new_rows),
                    "Inconsistent release row counts")
            if missing:
                differences.append({"library": name, "api": level, "kind": "missing_strong", "symbols": missing})
            summaries[name][str(level)] = {"strong": len(strong), "weak": len(weak),
                                          "missing_strong": missing,
                                          "unresolved_weak": [r["symbol"] for r in weak if not r["available_providers"]]}
    return differences, summaries


def inspect(native_dir, ndk, debug_report):
    require(sha(debug_report) == DEBUG_REPORT, "Wrong immutable debug receipt")
    debug = json.loads(debug_report.read_text())
    require(debug["apk_sha256"] == DEBUG_APK and debug["ndk_revision"] == NDK_REVISION and
            debug["all_strong_available"] is True and debug["runtime_certified"] is False,
            "Unexpected debug receipt identity")
    props = (ndk / "source.properties").read_text()
    require(re.search(r"^Pkg\.Revision\s*=\s*" + re.escape(NDK_REVISION) + r"\s*$", props, re.M), "Wrong NDK")
    root = ndk / "toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android"
    native = {name: native_dir / name for name in NAMES}
    require(all(sha(native[n]) == RELEASE[n] for n in NAMES), "Wrong release library digest")
    dyn = {name: readelf(p, "--dyn-syms", "--wide") for name, p in native.items()}
    packaged = {n: parse_symbols(t)["exports"] for n,t in dyn.items()}
    result = {}
    for name, path in native.items():
        needed = re.findall(r"\(NEEDED\).*?\[([^]]+)\]", readelf(path, "-dW"))
        require(needed and len(needed) == len(set(needed)) and all(re.fullmatch(r"lib[A-Za-z0-9_+.-]+\.so", n) for n in needed),
                "Unexpected DT_NEEDED")
        imports = dynamic_imports(dyn[name], version_providers(readelf(path, "-VW")), needed)
        levels = {}
        for level in LEVELS:
            providers, hashes = {}, {}
            for lib in needed:
                if lib in packaged:
                    providers[lib] = packaged[lib]
                else:
                    stub = root / str(level) / lib
                    require(stub.is_file(), "Missing NDK stub " + str(stub))
                    providers[lib] = parse_symbols(readelf(stub, "--dyn-syms", "--wide"))["exports"]
                    hashes[lib] = sha(stub)
            rows = resolve(imports, needed, providers, level)
            strong = [r for r in rows if r["binding"] == "GLOBAL"]
            levels[str(level)] = {"strong_count": len(strong), "weak_count": len(rows)-len(strong),
                                  "missing_strong": [r["symbol"] for r in strong if not r["available_providers"]],
                                  "stub_sha256": hashes, "rows": rows}
        result[name] = {"needed": needed, "levels": levels}
    differences, summary = compare(debug["libraries"], result)
    return {"scope": "release_direct_import_ndk_replay_not_abi_or_runtime_certification",
            "release_sha256": RELEASE, "debug_report_sha256": DEBUG_REPORT,
            "ndk_revision": NDK_REVISION, "summary": summary, "differences": differences,
            "same_import_availability_as_debug": not differences, "libraries": result,
            "runtime_certified": False, "production_approved": False,
            "limits": ["Direct DT_NEEDED exports only; API21 default names and API23 versioned names.",
                       "Not a C++ ABI, namespace, relocation, dlopen/dlsym or physical-device linker test."]}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("native-dir", "ndk", "debug-report", "out"):
        p.add_argument("--" + key, type=Path, required=True)
    a = p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(), "Report must be new")
        r = inspect(a.native_dir, a.ndk, a.debug_report)
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(r, f, indent=2)
            f.write("\n")
        if r["differences"]:
            p.exit(1, "REVIEW: release import availability differs; inspect report\n")
        print("PASS release import inventory and NDK availability equal audited debug; not runtime certification")
    except (OSError, ValueError, KeyError, RuntimeError) as e:
        p.exit(2, "Release import replay failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
