#!/usr/bin/env python3
"""Read-only pinned failed menu run: distinguish launch from scene readiness.

Reports historical facts only; the APK's later behavior is not inferred.
"""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path,PurePosixPath

PIN="28d3e6bca98c8ecb412e9cb97e1272859543b0c2f062ac1b018f0d653a2bc8b8"
COMMIT="3a9e47bac8aec1e591817ea6f87860874d9163e7"
APK="e5a19149facb836300e2bfd8f6b6324da51ab44a9958cdd7b7ccf28a21fbecf6"
REF="bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2"
RUN=49375158735
ARTIFACT=16801904254
ROOT="pending_orders/android/"
EXPECTED={ROOT+n for n in ("device.json","final-logcat.txt","initial-launch.txt","initial-pid.txt","install.txt","launcher.txt","safe-menu/slots-before.json","startup-preflight.json")}
EXPECTED|={"pending_orders/"+n for n in ("apk.sha256","harness.sha256","harness_commit.txt","main-source.sha256","pending-reference.json","pending-reference.sha256","source_commit.txt")}
EXPECTED|={"api36-device/"+n for n in ("abi.txt","navigation-mode.txt","page-size.txt","sdk.txt")}


def require(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def audit(path):
    require(path.stat().st_size<2*1024*1024,"Unexpected failed archive size")
    raw=path.read_bytes()
    require(sha(raw)==PIN,"Failed archive digest mismatch")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        entries=z.infolist();seen=set();total=0
        for e in entries:
            p=PurePosixPath(e.filename)
            require(not p.is_absolute() and ".." not in p.parts and p.as_posix()==e.filename and e.filename not in seen,"Unsafe archive inventory")
            seen.add(e.filename);total+=e.file_size
            require(total<16*1024*1024 and not e.is_dir(),"Unexpected expanded archive")
        require(seen==EXPECTED,"Wrong failed archive inventory")
        data={n:z.read(n) for n in seen}
    def read(n):return data[n].decode("utf-8").strip()
    require(read("pending_orders/source_commit.txt")==read("pending_orders/harness_commit.txt")==COMMIT,"Wrong source identity")
    require(read("pending_orders/apk.sha256").split()==[APK,"TARVOKA-playable-emulator-qa.apk"],"Wrong APK receipt")
    require(sha(data["pending_orders/pending-reference.json"])==REF and
            read("pending_orders/pending-reference.sha256").split()==[REF,"pending-reference.json"],"Wrong reference")
    require(read("api36-device/sdk.txt")=="36" and read("api36-device/navigation-mode.txt")=="2" and
            "x86_64" in read("api36-device/abi.txt").split(","),"Wrong emulator identity")
    launch=read(ROOT+"initial-launch.txt")
    require("Status: ok" in launch.splitlines() and "LaunchState: COLD" in launch.splitlines(),"No successful cold launch receipt")
    pid=read(ROOT+"initial-pid.txt")
    require(re.fullmatch(r"[1-9]\d*",pid),"Bad initial PID")
    all_logs=read(ROOT+"final-logcat.txt").splitlines()
    logs=[line for line in all_logs if re.search(r"\(\s*"+pid+r"\):",line)]
    def count(s):return sum(s in l for l in logs)
    require(count("Completed initialization for Godot plugin TarvokaSafeInsets")==1,"Native plugin not registered")
    require(count("OnGodotSetupCompleted")==1,"Missing terminal engine setup")
    require(count("TARVOKA_NAV_VISIBLE_LAB")==1,"Missing navigation bridge receipt")
    require(count("TARVOKA_SAFE_INSETS")==count("TARVOKA_SAFE_MENU")==count("TARVOKA_SAFE_HUD")==0,"Unexpected geometry sample")
    require(json.loads(data[ROOT+"safe-menu/slots-before.json"])=={},"Unexpected early slot receipt")
    require(not any(re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",l) for l in logs),"Unexpected fatal log")
    setup=next(i for i,l in enumerate(logs) if "OnGodotSetupCompleted" in l)
    return {"status":"PASS","scope":"historical failed archive diagnosis only","run":RUN,"artifact":ARTIFACT,
            "runtime_status":"FAILED","archive_files":len(data),"initial_pid":pid,"initial_launch_ok":True,
            "native_plugin_registered":True,"engine_setup_completed_log_index":setup,
            "initial_pid_log_lines":len(logs),"setup_is_last_initial_pid_log":setup==len(logs)-1,
            "graphics_uniform_link_errors":count("Fragment shader active uniforms exceed"),
            "native_geometry_receipts":0,"menu_geometry_receipts":0,"hud_geometry_receipts":0,
            "early_slot_inventory_empty":True,"rendered_frame_receipt_present":False,"canonical_runtime_receipt_present":False,
            "root_cause_proven":False,"production_approved":False}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("archive",type=Path)
    print(json.dumps(audit(p.parse_args().archive),indent=2))
