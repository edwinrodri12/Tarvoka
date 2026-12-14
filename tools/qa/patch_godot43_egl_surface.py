#!/usr/bin/env python3
"""Experimental QA-only patch for the pinned Godot 4.3 Android GL thread.

Uses original AOSP/Godot Apache-2.0 source from the exact official revision.
No production template, native library, release key or user data is changed.
Do not ship the output until independently validated on Android hardware.
"""
import argparse
import hashlib
import io
import json
import os
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

REVISION="77dcf97d82cbfe4e4615475fa52ca03da645dbd8"
SOURCE_BLOB="6a4e9da699e3769e3a903fd35620b7065b82cf97"
PREFIX="org/godotengine/godot/gl/GLSurfaceView"


def require(ok,message):
    if not ok: raise ValueError(message)


def sha(data): return hashlib.sha256(data).hexdigest()


def blob(data): return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()


def transform(source):
    """Only five exact, single-occurrence changes. Never add UI-thread waits."""
    require("mSurfaceGeneration" not in source and "observedSurfaceGeneration" not in source,
            "Source already contains experimental surface generation guard")
    changes=[
        ("\t\t\t\tRunnable finishDrawingRunnable = null;\n",
         "\t\t\t\tRunnable finishDrawingRunnable = null;\n"
         "\t\t\t\tlong observedSurfaceGeneration = -1;\n"),
        ("\t\t\t\t\t\t\t// Have we lost the SurfaceView surface?\n",
         "\t\t\t\t\t\t\t// TARVOKA experimental: a destroy/create can occur between GL iterations.\n"
         "\t\t\t\t\t\t\t// An old in-flight swap must not poison the replacement surface.\n"
         "\t\t\t\t\t\t\tif (observedSurfaceGeneration != mSurfaceGeneration) {\n"
         "\t\t\t\t\t\t\t\tif (mSurfaceIsBad || mHaveEglSurface) {\n"
         "\t\t\t\t\t\t\t\t\tLog.i(\"TARVOKA_EGL_QA\", \"renew surface generation \" + mSurfaceGeneration);\n"
         "\t\t\t\t\t\t\t\t}\n"
         "\t\t\t\t\t\t\t\tstopEglSurfaceLocked();\n"
         "\t\t\t\t\t\t\t\tobservedSurfaceGeneration = mSurfaceGeneration;\n"
         "\t\t\t\t\t\t\t\tmSurfaceIsBad = false;\n"
         "\t\t\t\t\t\t\t\tmSizeChanged = true;\n"
         "\t\t\t\t\t\t\t\tmRequestRender = true;\n"
         "\t\t\t\t\t\t\t}\n\n"
         "\t\t\t\t\t\t\t// Have we lost the SurfaceView surface?\n"),
        ("\t\t\t\tmHasSurface = true;\n\t\t\t\tmFinishedCreatingEglSurface = false;",
         "\t\t\t\t++mSurfaceGeneration;\n\t\t\t\tmHasSurface = true;\n\t\t\t\tmFinishedCreatingEglSurface = false;"),
        ("\t\t\t\tmHasSurface = false;\n\t\t\t\tsGLThreadManager.notifyAll();",
         "\t\t\t\t++mSurfaceGeneration;\n\t\t\t\tmHasSurface = false;\n\t\t\t\tsGLThreadManager.notifyAll();"),
        ("\t\tprivate boolean mHasSurface;\n",
         "\t\tprivate boolean mHasSurface;\n\t\tprivate long mSurfaceGeneration; // guarded by sGLThreadManager\n"),
    ]
    for old,new in changes:
        require(source.count(old)==1,"Unexpected pinned source context: "+old.strip())
        source=source.replace(old,new)
    return source


def inventory(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        names=z.namelist()
        require(len(names)==len(set(names)) and z.testzip() is None,"Invalid ZIP inventory")
        return {n:z.read(n) for n in names if not n.endswith("/")}


def rewrite(data,replacements):
    original=inventory(data)
    require(set(replacements)<=set(original),"Refusing to add ZIP entries")
    out=io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(data)) as src, zipfile.ZipFile(out,"w") as dst:
        for entry in src.infolist():
            dst.writestr(entry,replacements.get(entry.filename,src.read(entry)))
    result=out.getvalue()
    actual=inventory(result)
    require(set(actual)==set(original),"ZIP inventory changed")
    require(all(actual[k]==replacements.get(k,v) for k,v in original.items()),"Unexpected ZIP mutation")
    return result


def is_gl_class(name):
    return bool(re.fullmatch(re.escape(PREFIX)+r"(?:\$[\w$]+)?\.class",name))


def patch(source,android_jar,aar,out):
    require(source.is_file() and android_jar.is_file() and aar.is_file(),"Missing pinned source/SDK/AAR")
    require(aar.resolve()!=out.resolve() and not out.exists(),"Refusing in-place or existing output")
    raw=source.read_bytes()
    require(blob(raw)==SOURCE_BLOB,"Source is not exact Godot 4.3 GLSurfaceView blob")
    changed=transform(raw.decode("utf-8")).encode("utf-8")
    original=aar.read_bytes()
    nested=inventory(original)
    require("classes.jar" in nested,"Official AAR missing classes.jar")
    classes=inventory(nested["classes.jar"])
    group={name for name in classes if is_gl_class(name)}
    require(PREFIX+".class" in group and PREFIX+"$GLThread.class" in group,"Missing original GL class group")
    with tempfile.TemporaryDirectory(prefix="tarvoka-egl-qa-") as temp:
        root=Path(temp);java=root/"GLSurfaceView.java";java.write_bytes(changed)
        dest=root/"classes";dest.mkdir()
        dependencies=root/"official-classes.jar";dependencies.write_bytes(nested["classes.jar"])
        # Official Godot 4.3 Android project targets Java 17; use its SDK34.
        subprocess.run(["javac","-source","17","-target","17","-classpath",os.pathsep.join((str(android_jar),str(dependencies))),
                        "-d",str(dest),str(java)],check=True)
        compiled={p.relative_to(dest).as_posix():p.read_bytes() for p in dest.rglob("*.class")}
    require(set(compiled)==group,"Compiled class group differs from official AAR")
    modified=sorted(name for name in group if classes[name]!=compiled[name])
    require(PREFIX+"$GLThread.class" in modified,"GLThread bytecode not changed")
    new_jar=rewrite(nested["classes.jar"],compiled)
    result=rewrite(original,{"classes.jar":new_jar})
    out.parent.mkdir(parents=True,exist_ok=True)
    out.write_bytes(result)
    return dict(schema=1,status="PASS",scope="QA-only Java AAR experiment, not device certification",
                godot_revision=REVISION,source_blob=SOURCE_BLOB,source_sha256=sha(raw),
                patched_source_sha256=sha(changed),original_aar_sha256=sha(original),
                patched_aar_sha256=sha(result),class_count=len(group),changed_classes=modified,
                original_classes={n:sha(classes[n]) for n in sorted(group)},
                patched_classes={n:sha(compiled[n]) for n in sorted(group)},
                unchanged_nonclass_entries=len(nested)-1,unchanged_other_classes=len(classes)-len(group))


def dex_entries(entries):
    return {n:v for n,v in entries.items() if re.fullmatch(r"classes\d*\.dex",n)}


def signature_entry(name):
    return bool(re.fullmatch(r"META-INF/(?:MANIFEST\.MF|[^/]+\.(?:SF|RSA|DSA|EC)|SIG-[^/]+)",name,re.I))


def nondex_entries(entries):
    return {n:v for n,v in entries.items() if n not in dex_entries(entries) and not signature_entry(n)}


def transplant(control,stock_template,patched_template,out):
    """Use one game export; modify only the exact matching template dex group."""
    require(not out.exists() and out.resolve() not in {p.resolve() for p in (control,stock_template,patched_template)},
            "Refusing existing or in-place APK")
    source=control.read_bytes()
    a=inventory(source)
    stock=dex_entries(inventory(stock_template.read_bytes()))
    patched=dex_entries(inventory(patched_template.read_bytes()))
    require(stock and dex_entries(a)==stock,"Control APK dex differs from stock template")
    require(set(stock)==set(patched) and stock!=patched,"Unexpected patched dex inventory")
    marker=b"TARVOKA_EGL_QA"
    require(not any(marker in v for v in stock.values()) and any(marker in v for v in patched.values()),
            "Experimental Java marker missing or already in control")
    require(all(v.startswith(b"dex\n") for v in (*stock.values(),*patched.values())),"Invalid dex magic")
    with zipfile.ZipFile(io.BytesIO(source)) as src, zipfile.ZipFile(out,"w") as dst:
        for entry in src.infolist():
            if signature_entry(entry.filename):
                continue
            dst.writestr(entry,patched.get(entry.filename,src.read(entry)))
    result=inventory(out.read_bytes())
    require(not any(signature_entry(n) for n in result),"Unsigned output still contains signatures")
    require(nondex_entries(result)==nondex_entries(a) and dex_entries(result)==patched,
            "Transplant changed non-dex content")
    return dict(schema=1,status="PASS",control_sha256=sha(source),unsigned_sha256=sha(out.read_bytes()),
                untouched_entries=len(nondex_entries(a)),stock_dex={n:sha(v) for n,v in stock.items()},
                patched_dex={n:sha(v) for n,v in patched.items()})


def compare_apks(control,patched,historical):
    archives=[inventory(p.read_bytes()) for p in (control,patched,historical)]
    a,b,h=archives
    def files(d,prefix): return {n:sha(v) for n,v in d.items() if n.startswith(prefix)}
    require(files(a,"assets/")==files(b,"assets/") and files(a,"assets/"),
            "Game resources differ between template variants")
    require(files(a,"lib/")==files(b,"lib/") and files(a,"lib/"),
            "Native libraries differ between template variants")
    engine="lib/x86_64/libgodot_android.so"
    require(a[engine]==b[engine]==h[engine],"Native Godot library differs from historical APK")
    require(a.get("AndroidManifest.xml")==b.get("AndroidManifest.xml"),"Manifest differs")
    require(nondex_entries(a)==nondex_entries(b),"Non-dex package content differs")
    da={n:sha(v) for n,v in dex_entries(a).items()}
    db={n:sha(v) for n,v in dex_entries(b).items()}
    require(da and db and da!=db,"No Java dex difference")
    return dict(schema=1,status="PASS",asset_count=len(files(a,"assets/")),assets_identical=True,
                native_libraries_identical=True,engine_sha256=sha(a[engine]),manifest_identical=True,
                all_nondex_entries_identical=True,nondex_entry_count=len(nondex_entries(a)),
                control_sha256=sha(control.read_bytes()),patched_sha256=sha(patched.read_bytes()),
                historical_sha256=sha(historical.read_bytes()),control_dex=da,patched_dex=db)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="command",required=True)
    a=sub.add_parser("patch")
    for name in ("source","android_jar","aar","out"): a.add_argument(name,type=Path)
    b=sub.add_parser("compare")
    for name in ("control","patched","historical"): b.add_argument(name,type=Path)
    c=sub.add_parser("transplant")
    for name in ("control","stock_template","patched_template","out"): c.add_argument(name,type=Path)
    args=p.parse_args()
    try:
        if args.command=="patch": result=patch(args.source,args.android_jar,args.aar,args.out)
        elif args.command=="transplant": result=transplant(args.control,args.stock_template,args.patched_template,args.out)
        else: result=compare_apks(args.control,args.patched,args.historical)
        print(json.dumps(result,indent=2))
    except (OSError,ValueError,KeyError,subprocess.SubprocessError,zipfile.BadZipFile) as e:
        p.exit(1,"Experimental EGL QA failed: "+str(e)+"\n")


if __name__=="__main__":
    main()
