#!/usr/bin/env python3
"""Reaudit exact immutable API36 Back experiment receipts; never installs APKs."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

PINS={
 "legacy":("937de2f3e74daf5199e361443ea3b09f524e7bc5","204e209580456fa1389fc44d96b4e2f35ce4047651624360e3a84885b6a28c46",False),
 "modern":("de497a6266027be60e29aaee766c40cb16189fda","d8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de",True),
}
APK="TARVOKA-playable-emulator-qa.apk"
def need(ok,msg):
    if not ok:raise ValueError(msg)
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return p.read_text().strip()
def bridge_count(log,pid,expected):
    need(re.fullmatch(r"[1-9][0-9]*",pid),"Invalid original PID")
    rows=[l for l in log.splitlines() if "TARVOKA_BACK_BRIDGE" in l]
    pattern=r"^I/TARVOKA_BACK_BRIDGE\s*\(\s*"+pid+r"\): committed$"
    if expected:
        need(len(rows)==1 and re.fullmatch(pattern,rows[0]),"Expected exactly one committed callback from original PID")
    else:need(not rows,"Unexpected modern bridge callback in legacy experiment")
    return len(rows)
def inspect(root,variant):
    from audit_android_lifecycle_artifacts import audit_mode
    from audit_android_pending_order import audit
    head,apk_hash,modern=PINS[variant]
    apkdir=root/"apk";build=root/"build";menu=root/"menu/android_playable";pending=root/"pending/pending_orders"
    apk=apkdir/APK
    need(sha(apk)==apk_hash,"Unexpected APK bytes")
    for d in (apkdir,build,menu,pending):
        need(read(d/"source_commit.txt")==head,"Mismatched experiment checkout")
        expected=("build/" if d==build else "")+APK
        need(read(d/"apk.sha256").split()==[apk_hash,expected],"Mismatched APK receipt")
    manifest=read(build/"api36-manifest.txt")
    flag=re.findall(r"^\s*A: android:enableOnBackInvokedCallback\(0x[0-9a-fA-F]+\)=\(type 0x12\)(0x[0-9a-f]+)$",manifest,re.M)
    need(flag==["0xffffffff" if modern else "0x0"],"Wrong packaged Back policy")
    ref=apkdir/"pending-reference.json"
    need(sha(ref)==sha(pending/"pending-reference.json"),"Wrong pending reference")
    for r in (root/"menu/api36-device",root/"pending/api36-device"):
        need(read(r/"sdk.txt")=="36" and read(r/"page-size.txt")=="4096","Wrong emulator profile")
    lifecycle=audit_mode(menu,"normal",head,apk_hash,settings_layout="audio-v1",expected_sdk="36")
    orders=audit(apk,ref,pending/"android",cancel_with_back=True,require_trace=True,expected_sdk="36")
    callback_menu=bridge_count(read(menu/"pre-stop-process-logcat.txt"),lifecycle["pid"],modern)
    callback_orders=bridge_count(read(pending/"android/final-logcat.txt"),orders["original_pid"],modern)
    return {"status":"PASS","variant":variant,"source_commit":head,"apk_sha256":apk_hash,
            "lifecycle":lifecycle,"pending_orders":orders,"callback_counts":{"menu":callback_menu,"pending":callback_orders},
            "physical_certified":False,"gesture_certified":False,"production_approved":False}
def main():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--root",required=True,type=Path);a.add_argument("--out",required=True,type=Path)
    p=a.parse_args()
    r={v:inspect(p.root/v,v) for v in PINS}
    need(r["legacy"]["pending_orders"]["states"]==r["modern"]["pending_orders"]["states"],"Variant saved states differ")
    with p.out.open("x") as f:json.dump(r,f,indent=2);f.write("\n")
    print("PASS both archived API36 variants, exact native callback attribution and matching saved states")
if __name__=="__main__":main()
