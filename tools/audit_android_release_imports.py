#!/usr/bin/env python3
"""Resolve every strong release native dynamic import against exact sibling
or pinned NDK direct-provider stubs. Static only; never a device/linker claim.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess

from audit_android_full_imports import dynamic_imports, resolve, LEVELS
from audit_android_min_api_symbols import NDK_REVISION, readelf, version_providers
from audit_android_native_symbols import parse_symbols, sha
from prepare_android_api36_release_lab import pinned_release, NAMES, RELEASE_HEAD, need


def inspect(native_dir, ndk, pins, read=readelf):
    need(set(pins)==NAMES, "Wrong library pins")
    props=(ndk/"source.properties").read_text()
    need(re.search(r"^Pkg\.Revision\s*=\s*"+re.escape(NDK_REVISION)+r"\s*$",props,re.M),
         "Wrong NDK revision")
    sysroot=ndk/"toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android"
    paths={name:native_dir/name for name in sorted(NAMES)}
    need(all(p.is_file() and not p.is_symlink() and sha(p)==pins[n] for n,p in paths.items()),"Native input changed")
    dynsym={n:read(p,"--dyn-syms","--wide") for n,p in paths.items()}
    packaged={n:parse_symbols(t)["exports"] for n,t in dynsym.items()}
    report={}
    caches={}
    for name,path in paths.items():
        needed=re.findall(r"\(NEEDED\).*?\[([^]]+)\]",read(path,"-dW"))
        need(needed and len(needed)==len(set(needed)) and
             all(re.fullmatch(r"lib[A-Za-z0-9_+.-]+\.so",n) for n in needed),"Invalid DT_NEEDED inventory")
        imports=dynamic_imports(dynsym[name],version_providers(read(path,"-VW")),needed)
        by_level={}
        for level in LEVELS:
            providers,hashes={},{}
            for lib in needed:
                if lib in packaged:
                    providers[lib]=packaged[lib]
                else:
                    stub=sysroot/str(level)/lib
                    need(stub.is_file() and not stub.is_symlink(),"Missing or unsafe NDK stub: "+str(stub))
                    key=(level,lib)
                    if key not in caches:
                        caches[key]=(parse_symbols(read(stub,"--dyn-syms","--wide"))["exports"],sha(stub))
                    providers[lib],hashes[lib]=caches[key]
            rows=resolve(imports,needed,providers,level)
            strong=[r for r in rows if r["binding"]=="GLOBAL"]
            by_level[str(level)]={"strong_count":len(strong),"weak_count":len(rows)-len(strong),
                                  "missing_strong":[r["symbol"] for r in strong if not r["available_providers"]],
                                  "stub_sha256":hashes,"rows":rows}
        report[name]={"needed":needed,"levels":by_level}
    need(all(sha(p)==pins[n] for n,p in paths.items()),"Native input changed during audit")
    return {"scope":"release_template_static_direct_imports_only","native_release_commit":RELEASE_HEAD,
            "native_sha256":pins,"ndk_revision":NDK_REVISION,"libraries":report,
            "all_strong_available":not any(level["missing_strong"] for lib in report.values() for level in lib["levels"].values()),
            "runtime_certified":False,"production_approved":False,
            "limits":["Direct DT_NEEDED providers only; not transitive linker resolution or relocations.",
                      "API21 default names and API23 exact versions are separate checks.",
                      "Weak imports recorded but not required; no ABI or dlopen/dlsym certification."]}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("native-dir","ndk","receipt","commit-path","out"):
        p.add_argument("--"+name,type=Path,required=True)
    p.add_argument("--receipt-sha",required=True)
    a=p.parse_args()
    try:
        need(not a.out.exists() and not a.out.is_symlink(),"Output must be new")
        pins=pinned_release(a.native_dir,a.receipt,a.receipt_sha,a.commit_path)
        result=inspect(a.native_dir,a.ndk,pins)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(result,f,indent=2);f.write("\n")
        if not result["all_strong_available"]:
            p.exit(1,"REVIEW: unavailable strong release native imports; see receipt\n")
        print("PASS all release strong imports in pinned NDK providers; no device claim")
    except (OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError) as e:
        p.exit(2,"Release imports audit blocked: "+str(e)+"\n")


if __name__=="__main__":
    main()
