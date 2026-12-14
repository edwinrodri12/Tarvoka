#!/usr/bin/env python3
"""Reuse the exact emulator-proven AndroidX bridge in a disposable ARM64 lab."""
import argparse
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET

from prepare_android_api36_x86 import bridge_activity, bridge_manifest, verify_back_tree
from harden_api36_release import PATHS, canon, need, ANDROID

ORIGINAL="9347eceacd602c2bf07b07b491bdff07388672a5f3244fdd454d67cf1353e099"
PATCHED="1d1eddfb01ecaaa01b8bd70b1efbc47eb37b96daaefe384a50b2a5e04673c056"
KEY=ANDROID+"enableOnBackInvokedCallback"

def sha(data):return hashlib.sha256(data).hexdigest()

def activity_patch(data):
    need(sha(data)==ORIGINAL,"Launcher source differs from tested stock template")
    patched=bridge_activity(data)
    need(sha(patched)==PATCHED,"Launcher bridge differs from emulator-proven source")
    return patched

def compare_manifest(old,new):
    a,b=ET.fromstring(old),ET.fromstring(new)
    need(not any(KEY in x.attrib for x in a.iter()),"Unexpected baseline Back policy")
    launch=[x for x in b.findall("application/activity") if x.get(ANDROID+"name")=="com.godot.game.GodotApp"]
    need(len(launch)==1 and launch[0].get(KEY)=="true","Missing exact launcher-only bridge policy")
    del launch[0].attrib[KEY]
    need(not any(KEY in x.attrib for x in b.iter()),"Unexpected additional Back policy")
    need(canon(a)==canon(b),"Unrelated manifest changes")
    return True

def prepare(build):
    need(build.parts[-2:]==("android","build") and build.is_dir() and not build.is_symlink(),"Not isolated Android template")
    manifest=build/"AndroidManifest.xml";activity=build/"src/com/godot/game/GodotApp.java"
    provider=build/"res/xml/godot_provider_paths.xml"
    need(all(p.is_file() and not p.is_symlink() for p in (manifest,activity,provider)),"Missing template inputs")
    need(provider.read_bytes()==PATHS.encode(),"Unexpected provider overlay")
    old_manifest=manifest.read_bytes();old_activity=activity.read_bytes()
    need(not list(ET.fromstring(old_manifest).iter("profileable")),"Profileable was not removed")
    updated_manifest=bridge_manifest(old_manifest);updated_activity=activity_patch(old_activity)
    try:
        manifest.write_bytes(updated_manifest)
        activity.write_bytes(updated_activity)
    except OSError:
        manifest.write_bytes(old_manifest);activity.write_bytes(old_activity)
        raise
    return {"scope":"isolated_arm64_release_back_bridge_candidate","reference_x86_commit":"de497a6266027be60e29aaee766c40cb16189fda",
            "reference_x86_replay_run":49213985988,"activity_original_sha256":ORIGINAL,"activity_patched_sha256":PATCHED,
            "manifest_before_sha256":sha(old_manifest),"manifest_after_sha256":sha(updated_manifest),
            "provider_overlay_sha256":sha(provider.read_bytes()),"runtime_certified":False,"production_approved":False}

def main():
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest="cmd",required=True)
    a=sub.add_parser("prepare");a.add_argument("--build",type=Path,required=True);a.add_argument("--out",type=Path,required=True)
    a=sub.add_parser("compare");a.add_argument("--old",type=Path,required=True);a.add_argument("--new",type=Path,required=True);a.add_argument("--apk-tree",type=Path,required=True)
    a=p.parse_args()
    try:
        if a.cmd=="prepare":
            need(not a.out.exists() and not a.out.is_symlink(),"Receipt must be new")
            result=prepare(a.build)
            with a.out.open("x",encoding="utf-8") as f:json.dump(result,f,indent=2);f.write("\n")
        else:
            compare_manifest(a.old.read_bytes(),a.new.read_bytes())
            verify_back_tree(a.apk_tree.read_text())
            print("PASS exact launcher-only modern Back flag in AAB and APK; no runtime claim")
    except (OSError,ValueError,ET.ParseError) as e:p.exit(1,"Release Back preparation blocked: "+str(e)+"\n")
if __name__=="__main__":main()
