#!/usr/bin/env python3
"""Audit all strong dynamic imports against direct DT_NEEDED providers.

API 21 checks default names (pre-symbol-versioning); API 23 checks exact
version for versioned imports. This is static NDK availability, not linker
execution, transitive namespace resolution, relocation or C++ ABI validation.
"""
import argparse
import json
from pathlib import Path
import re
import tempfile
import zipfile

from audit_android_native_symbols import CANDIDATE, NAMES, PREFIX, parse_symbols, sha, split_symbol
from audit_android_min_api_symbols import NDK_REVISION, readelf, version_providers

LEVELS = (21, 23)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def dynamic_imports(text, versions, needed):
    rows = {}
    for line in text.splitlines():
        c = line.split()
        if len(c) < 8 or not re.fullmatch(r"\d+:", c[0]) or c[6] != "UND" or c[4] not in ("GLOBAL", "WEAK"):
            continue
        name, version, _ = split_symbol(c[7])
        provider = None
        if version:
            require(len(c) == 9 and re.fullmatch(r"\(\d+\)", c[8]), "Missing import version index")
            i = int(c[8][1:-1])
            require(i in versions, "Unknown import version index")
            provider, declared = versions[i]
            require(provider in needed and declared == version, "Import version/provider mismatch")
        else:
            require(len(c) == 8, "Unexpected unversioned import suffix")
        key = (name, version, provider, c[4])
        require(key not in rows, "Duplicate dynamic import: " + c[7])
        rows[key] = c[3]
    require(bool(rows), "Missing dynamic imports")
    return rows


def resolve(imports, needed, providers, level):
    require(level in LEVELS and set(needed) == set(providers), "Invalid provider inventory")
    result = []
    for (name, version, declared, bind), typ in sorted(imports.items(), key=lambda x: (x[0][0], x[0][1], x[0][2] or "", x[0][3])):
        candidates = [declared] if declared else needed
        matches = []
        for lib in candidates:
            require(lib in providers, "Missing declared provider")
            exact = bool(version and (level >= 23 or lib in NAMES))
            if any(n == name and (v == version if exact else default)
                   for n, v, default in providers[lib]):
                matches.append(lib)
        result.append({"symbol": name + ("@" + version if version else ""), "binding": bind,
                       "type": typ, "declared_provider": declared, "available_providers": matches})
    return result


def inspect(apk, ndk):
    require(sha(apk) == CANDIDATE, "Wrong signed lab APK")
    props = (ndk / "source.properties").read_text()
    require(re.search(r"^Pkg\.Revision\s*=\s*" + re.escape(NDK_REVISION) + r"\s*$", props, re.M), "Wrong NDK revision")
    sysroot = ndk / "toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android"
    report = {}
    with zipfile.ZipFile(apk) as z, tempfile.TemporaryDirectory() as tmp:
        native = {}
        for name in NAMES:
            path = Path(tmp) / name
            path.write_bytes(z.read(PREFIX + name))
            native[name] = path
        dynsym = {name: readelf(p, "--dyn-syms", "--wide") for name, p in native.items()}
        packaged = {name: parse_symbols(t)["exports"] for name, t in dynsym.items()}
        for name, path in native.items():
            needed = re.findall(r"\(NEEDED\).*?\[([^]]+)\]", readelf(path, "-dW"))
            require(needed and len(needed) == len(set(needed)), "Invalid DT_NEEDED inventory")
            require(all(re.fullmatch(r"lib[A-Za-z0-9_+.-]+\.so", lib) for lib in needed), "Unexpected DT_NEEDED name")
            imports = dynamic_imports(dynsym[name], version_providers(readelf(path, "-VW")), needed)
            by_level = {}
            for level in LEVELS:
                providers, hashes = {}, {}
                for lib in needed:
                    if lib in packaged:
                        providers[lib] = packaged[lib]
                    else:
                        stub = sysroot / str(level) / lib
                        require(stub.is_file(), "Missing NDK stub: " + str(stub))
                        providers[lib] = parse_symbols(readelf(stub, "--dyn-syms", "--wide"))["exports"]
                        hashes[lib] = sha(stub)
                rows = resolve(imports, needed, providers, level)
                strong = [r for r in rows if r["binding"] == "GLOBAL"]
                missing = [r["symbol"] for r in strong if not r["available_providers"]]
                by_level[str(level)] = {"strong_count": len(strong), "weak_count": len(rows)-len(strong),
                                        "missing_strong": missing, "stub_sha256": hashes, "rows": rows}
            report[name] = {"needed": needed, "levels": by_level}
    return {"scope": "all_direct_dynamic_imports_static_ndk_availability_only",
            "apk_sha256": CANDIDATE, "ndk_revision": NDK_REVISION, "libraries": report,
            "all_strong_available": not any(v["missing_strong"] for lib in report.values() for v in lib["levels"].values()),
            "runtime_certified": False,
            "limits": ["Only direct DT_NEEDED exports, not transitive linker namespaces or actual binding.",
                       "API21 names and API23 exact versions are separate checks.",
                       "Weak imports are recorded but do not block; symbol types are recorded, not ABI-validated.",
                       "Does not resolve dynamic dlopen/dlsym, relocations or device-specific libraries."]}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ("apk", "ndk", "out"):
        p.add_argument("--" + name, type=Path, required=True)
    a = p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(), "Report must be new")
        r = inspect(a.apk, a.ndk)
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(r, f, indent=2)
            f.write("\n")
        if not r["all_strong_available"]:
            p.exit(1, "REVIEW: missing direct provider availability; inspect report\n")
        print("PASS full strong import availability; not runtime certification")
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as e:
        p.exit(2, "Full import audit failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
