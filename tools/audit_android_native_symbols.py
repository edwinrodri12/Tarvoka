#!/usr/bin/env python3
"""Compare strong dynamic imports against exports of the sibling APK library.

This is a differential symbol inventory, not an Android linker simulation.
System libraries, namespaces, relocation order, symbol type/ABI and dlsym
are not resolved here. A missing formerly available sibling is a review gate.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

NAMES = ("libgodot_android.so", "libc++_shared.so")
ORIGINAL = "d876264dc274e542a8406f29997a015af54fc618bc5b647c128a4a4b15e84034"
CANDIDATE = "09f46555239928302dbcf75ced0ba81af98deee2ee479d647084025554f7048e"
PREFIX = "lib/arm64-v8a/"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def split_symbol(name):
    if "@@" in name:
        base, version = name.split("@@", 1)
        return base, version, True
    if "@" in name:
        base, version = name.split("@", 1)
        return base, version, False
    return name, "", True


def parse_symbols(text):
    imports, weak_imports, exports = set(), set(), set()
    rows = 0
    for line in text.splitlines():
        cols = line.split()
        if len(cols) < 8 or not re.fullmatch(r"\d+:", cols[0]):
            continue
        rows += 1
        _, _, _, typ, bind, vis, ndx, name = cols[:8]
        if bind not in ("GLOBAL", "WEAK", "UNIQUE", "GNU_UNIQUE"):
            continue
        base, version, default = split_symbol(name)
        require(bool(base) and ("@" not in base + version), "Malformed dynamic symbol")
        if ndx == "UND":
            if bind == "WEAK":
                weak_imports.add((base, version))
            else:
                imports.add((base, version))
        elif vis in ("DEFAULT", "PROTECTED"):
            exports.add((base, version, default))
    require(rows > 0 and bool(exports), "Missing dynamic symbol inventory")
    return {"imports": imports, "weak_imports": weak_imports, "exports": exports}


def supported(imp, exports):
    name, version = imp
    return any(n == name and (v == version if version else default)
               for n, v, default in exports)


def render(symbols):
    return sorted(n + ("@" + v if v else "") for n, v in symbols)


def differential(old, new):
    results = {}
    for name, sibling in (NAMES, NAMES[::-1]):
        before, after = old[name]["imports"], new[name]["imports"]
        old_exports, new_exports = old[sibling]["exports"], new[sibling]["exports"]
        # Index providers once; avoids O(imports * exports) on large Godot tables.
        def keys(exports):
            return {(n, v) for n, v, _ in exports} | {(n, "") for n, _, default in exports if default}
        old_keys, new_keys = keys(old_exports), keys(new_exports)
        previously_available = after & old_keys
        lost = previously_available - new_keys
        results[name] = {
            "sibling": sibling,
            "old_strong_import_count": len(before),
            "new_strong_import_count": len(after),
            "new_weak_import_count": len(new[name]["weak_imports"]),
            "new_sibling_export_count": len(new_exports),
            "candidate_strong_imports_available_from_sibling": len(after & new_keys),
            "lost_sibling_availability": render(lost),
            "new_strong_imports_without_candidate_sibling": render((after - before) - new_keys),
            "removed_strong_imports": render(before - after),
        }
    return {"scope": "differential_packaged_dynamic_symbols_not_linker_certification",
            "libraries": results,
            "no_lost_sibling_availability": not any(x["lost_sibling_availability"] for x in results.values()),
            "runtime_certified": False,
            "limits": ["Availability is not proof of actual symbol binding or ABI compatibility.",
                       "New imports not provided by the sibling may be supplied by Android system libraries.",
                       "Weak imports are counted separately, not treated as required.",
                       "Does not test relocations, JNI invocation, Android API level or device page size."]}


def inspect(apk, expected):
    require(sha(apk) == expected, "Wrong pinned APK SHA256")
    result = {}
    with zipfile.ZipFile(apk) as z, tempfile.TemporaryDirectory() as tmp:
        entries = z.infolist()
        names = [x.filename for x in entries]
        require(len(names) == len(set(names)), "Duplicate APK entries")
        require({n for n in names if n.startswith("lib/") and n.endswith(".so")} ==
                {PREFIX + n for n in NAMES}, "Unexpected native inventory")
        for name in NAMES:
            entry = z.getinfo(PREFIX + name)
            require(0 < entry.file_size <= 128 * 1024 * 1024, "Invalid library size")
            p = Path(tmp) / name
            p.write_bytes(z.read(entry))
            text = subprocess.check_output(["readelf", "--dyn-syms", "--wide", str(p)],
                                           text=True, env={"LC_ALL": "C", "PATH": "/usr/bin:/bin"})
            result[name] = parse_symbols(text)
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--original", type=Path, required=True)
    p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    try:
        require(not args.out.exists() and not args.out.is_symlink(), "Report must be a new path")
        report = differential(inspect(args.original, ORIGINAL), inspect(args.candidate, CANDIDATE))
        report.update(original_sha256=ORIGINAL, candidate_sha256=CANDIDATE)
        with args.out.open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
        if not report["no_lost_sibling_availability"]:
            p.exit(1, "REVIEW: candidate lost sibling symbol availability; see report\n")
        print("PASS differential sibling availability only; Android runtime not certified")
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, subprocess.CalledProcessError) as e:
        p.exit(2, "Symbol inventory failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
