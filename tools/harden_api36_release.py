#!/usr/bin/env python3
"""Restrict a disposable API36 release template; no game or production changes."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ANDROID="{http://schemas.android.com/apk/res/android}"
PROFILE=re.compile(r'(?m)^[ \t]*<profileable\s+android:shell="true"\s+android:enabled="true"\s+tools:targetApi="29"\s*/>[ \t]*\n')
PATHS='''<?xml version="1.0" encoding="utf-8"?>
<paths xmlns:android="http://schemas.android.com/apk/res/android">
    <files-path name="exports" path="exports/" />
</paths>
'''

def need(ok,message):
    if not ok:raise ValueError(message)

def sha(raw):return hashlib.sha256(raw).hexdigest()

def canon(e):
    return (e.tag,sorted(e.attrib.items()),(e.text or "").strip(),[canon(x) for x in e])

def patch_manifest(raw):
    s=raw.decode("utf-8")
    original=ET.fromstring(s)
    app=original.find("application")
    need(app is not None and len(app.findall("profileable"))==1,"Unexpected profileable declaration")
    patched,n=PROFILE.subn("",s)
    need(n==1,"Exact upstream profileable anchor missing")
    app.remove(app.find("profileable"))
    need(canon(original)==canon(ET.fromstring(patched)),"Manifest changed outside profileable")
    return patched.encode("utf-8")

def prepare(build):
    manifest=build/"AndroidManifest.xml"
    target=build/"res/xml/godot_provider_paths.xml"
    need(build.is_dir() and manifest.is_file() and not manifest.is_symlink(),"Invalid template")
    need(not target.exists() and not target.is_symlink(),"Refusing existing app provider overlay")
    need(all(not p.is_symlink() for p in (build, target.parent,target.parent.parent)),"Unsafe overlay path")
    raw=manifest.read_bytes()
    patched=patch_manifest(raw)
    target.parent.mkdir(parents=True,exist_ok=True)
    with target.open("x",encoding="utf-8") as f:f.write(PATHS)
    try:manifest.write_bytes(patched)
    except OSError:
        target.unlink()
        raise
    return {"scope":"isolated_template_hardening","manifest_before":sha(raw),
            "manifest_after":sha(patched),"provider_overlay_sha256":sha(PATHS.encode()),
            "profileable_removed":True,"fileprovider_exports_only":True,
            "runtime_certified":False,"production_approved":False}

def compare_manifest(old,new):
    old=ET.fromstring(old);new=ET.fromstring(new)
    app=old.find("application")
    need(app is not None and len(app.findall("profileable"))==1,"Expected previous lab profileable")
    prof=app.find("profileable")
    need(prof.get(ANDROID+"shell")=="true" and prof.get(ANDROID+"enabled")=="true","Wrong old profiling policy")
    app.remove(prof)
    need(canon(old)==canon(new),"Unexpected final manifest difference")
    return True

def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="cmd",required=True)
    a=sub.add_parser("prepare");a.add_argument("--build",type=Path,required=True);a.add_argument("--out",type=Path,required=True)
    a=sub.add_parser("compare");a.add_argument("--old",type=Path,required=True);a.add_argument("--new",type=Path,required=True)
    args=p.parse_args()
    try:
        if args.cmd=="prepare":
            need(not args.out.exists(),"Receipt must be new")
            r=prepare(args.build)
            with args.out.open("x",encoding="utf-8") as f:json.dump(r,f,indent=2);f.write("\n")
        else:
            compare_manifest(args.old.read_bytes(),args.new.read_bytes())
            print("PASS final merged manifest differs only by removal of profileable")
    except (OSError,ValueError,ET.ParseError) as e:p.exit(1,"Hardening failed: "+str(e)+"\n")
if __name__=="__main__":main()
