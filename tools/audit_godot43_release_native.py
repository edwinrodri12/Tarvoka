#!/usr/bin/env python3
"""Static comparison of an experimental Godot 4.3 release native template
with the previously audited debug native template. No APK or runtime claim.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from verify_android_native_elf import load_segments, require

DEBUG = {
    "libgodot_android.so": "87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8",
    "libc++_shared.so": "77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754",
}
JNI = re.compile(r"(?:Java_[A-Za-z0-9_]+|JNI_OnLoad|JNI_OnUnload)")


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_dynamic(text):
    needed = re.findall(r"\(NEEDED\).*?\[([^]\r\n]+)\]", text)
    soname = re.findall(r"\(SONAME\).*?\[([^]\r\n]+)\]", text)
    require(len(soname) == 1 and needed and len(needed) == len(set(needed)), "Invalid dynamic library metadata")
    return {"soname": soname[0], "needed": sorted(needed)}


def parse_symbols(text):
    jni = set()
    imports = set()
    for line in text.splitlines():
        fields = line.split()
        if len(fields) < 8 or not re.fullmatch(r"\d+:", fields[0]):
            continue
        _, _, _, kind, binding, visibility, index, name = fields[:8]
        if index == "UND" and binding == "GLOBAL":
            imports.add(name)
        if (index != "UND" and kind == "FUNC" and binding in ("GLOBAL","WEAK")
                and visibility in ("DEFAULT","PROTECTED") and JNI.fullmatch(name)):
            jni.add(name)
    return {"jni": sorted(jni), "strong_imports": sorted(imports)}


def inspect(path, readelf="readelf"):
    require(path.is_file() and not path.is_symlink(), "Missing native library: " + str(path))
    with path.open("rb") as stream:
        segments = load_segments(stream, path.stat().st_size, 16384)
    require(all(row["page_aligned"] for row in segments), "Incompatible PT_LOAD page alignment")
    def read(*args):
        return subprocess.check_output([readelf, "-W", *args, str(path)], text=True, timeout=60)
    return {"file": path.name, "sha256": sha(path), "bytes": path.stat().st_size,
            "segments": segments, **parse_dynamic(read("-d")), **parse_symbols(read("--dyn-syms"))}


def compare(debug, release):
    require(set(debug) == set(release) == set(DEBUG), "Wrong native library inventory")
    for name in DEBUG:
        d, r = debug[name], release[name]
        require(d["sha256"] == DEBUG[name], "Wrong audited debug baseline")
        require(d["soname"] == r["soname"] == name, "Changed SONAME")
        require(set(r["needed"]) <= set(d["needed"]), "Unexpected new DT_NEEDED dependency")
        require(all(x["page_aligned"] for x in r["segments"]), "Release native alignment failed")
    godot = "libgodot_android.so"
    cpp = "libc++_shared.so"
    require(release[godot]["sha256"] != debug[godot]["sha256"], "Release reused the debug engine")
    require(release[cpp]["sha256"] == debug[cpp]["sha256"], "Release libc++ changed")
    require({"libc.so","libc++_shared.so"} <= set(release[godot]["needed"]), "Missing required native dependency")
    baseline = set(debug[godot]["jni"])
    require(len(baseline) == 37 and baseline <= set(release[godot]["jni"]), "Required Java/JNI export missing")
    old, new = set(debug[godot]["strong_imports"]), set(release[godot]["strong_imports"])
    return {"scope":"experimental_release_native_static_only", "target":"template_release",
            "native_alignment_pass":True, "debug_required_jni":len(baseline),
            "release_jni":len(release[godot]["jni"]), "new_strong_imports":sorted(new-old),
            "removed_strong_imports":sorted(old-new), "debug":debug, "release":release,
            "apk_exported":False, "runtime_certified":False, "production_approved":False}


def audit(debug_dir, release_dir, readelf="readelf"):
    tables=[]
    for folder in (debug_dir, release_dir):
        require({p.name for p in folder.iterdir()} == set(DEBUG), "Unexpected native directory inventory")
        tables.append({name:inspect(folder/name,readelf) for name in DEBUG})
    return compare(*tables)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--debug-dir",type=Path,required=True)
    p.add_argument("--release-dir",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        result=audit(a.debug_dir,a.release_dir)
        with a.out.open("x",encoding="utf-8") as stream:
            json.dump(result,stream,indent=2)
            stream.write("\n")
        print("PASS static release native alignment, JNI continuity and exact libc++; no loader/device claim")
    except (ValueError,OSError,subprocess.SubprocessError) as exc:
        p.exit(1,"Release native audit failed: "+str(exc)+"\n")


if __name__=="__main__":
    main()
