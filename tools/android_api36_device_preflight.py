#!/usr/bin/env python3
"""Read-only eligibility for the exact isolated ARM64 API36 Back lab APK.

No install, launch, uninstall, setting changes or device-side file writes.
A report is not physical hardware attestation or runtime certification.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from android_16k_device_preflight import adb_reader, require

APK_SHA="f4bb8d4309e07d7a1450604fdeb661fb7ab3d14f97b1af34808f6b4b08ab6733"
APK_BYTES=35272244
PACKAGE="com.edwinrodri12.tarvoka.api36releaseqa"
PRODUCTION="com.edwinrodri12.tarvoka"
CANDIDATE_COMMIT="081de3e744a595692efd05018f44920886e4c38c"

def inspect(run):
    require(run("get-state")=="device","ADB target not ready")
    page=run("shell","getconf","PAGE_SIZE")
    sdk=run("shell","getprop","ro.build.version.sdk")
    machine=run("shell","uname","-m")
    abis=run("shell","getprop","ro.product.cpu.abilist").split(",")
    emu=[run("shell","getprop",key) for key in ("ro.kernel.qemu","ro.boot.qemu")]
    require(page.isdecimal() and sdk.isdecimal() and
            all(re.fullmatch(r"[A-Za-z0-9_-]+",x) for x in abis),"Malformed capability output")
    require(all(x in ("","0","1") for x in emu),"Unknown emulator property")
    current=run("shell","am","get-current-user")
    raw=run("shell","pm","list","users")
    users=re.findall(r"(?m)^\s*UserInfo\{(\d+):",raw)
    require(raw.startswith("Users:") and users and current.isdecimal() and current in users
            and len(users)==len(set(users)),"Cannot establish users")
    # Do not accept an incomplete list disguised as an inventory.
    require(len([x for x in raw.splitlines()[1:] if x.strip()])==len(users),
            "Unexpected user inventory row")
    registered={p:[] for p in (PRODUCTION,PACKAGE)}
    for u in sorted(users,key=int):
        rows=run("shell","pm","list","packages","--user",u,"-u",PRODUCTION).splitlines()
        require(all(re.fullmatch(r"package:[A-Za-z0-9_.]+",x) for x in rows),
                "Unexpected package inventory")
        for p in registered:
            if "package:"+p in rows:registered[p].append(int(u))
    # Re-read the user set and current user to detect concurrent user changes.
    require(run("shell","pm","list","users")==raw and
            run("shell","am","get-current-user")==current,"Android user state changed")
    blockers=[]
    if int(page)!=16384:blockers.append("not_16k")
    if int(sdk)!=36:blockers.append("not_api36")
    if machine!="aarch64" or "arm64-v8a" not in abis:blockers.append("not_native_arm64")
    if "1" in emu:blockers.append("emulator_flag_present")
    if registered[PRODUCTION]:blockers.append("production_package_registered")
    if registered[PACKAGE]:blockers.append("lab_package_registered")
    return {"scope":"read_only_exact_arm64_api36_lab_eligibility","candidate_commit":CANDIDATE_COMMIT,
            "apk_sha256":APK_SHA,"apk_bytes":APK_BYTES,"package":PACKAGE,
            "device_page_size":int(page),"sdk":int(sdk),"machine":machine,"abis":abis,
            "emulator_flag_reported":"1" in emu,"android_user_count":len(users),
            "registered_user_ids":registered,"blockers":blockers,
            "eligible_for_separate_lab_review":not blockers,
            "device_modified":False,"runtime_certified":False,"production_approved":False,
            "limits":["No emulator flag is not physical attestation.",
                      "Shell page size is not evidence of application linker mode.",
                      "No installation or execution; recheck immediately before a separately authorized isolated lab trial."]}

def validate_apk(path):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size==APK_BYTES,
            "Wrong exact laboratory APK size or path")
    with path.open("rb") as f:
        require(hashlib.file_digest(f,"sha256").hexdigest()==APK_SHA,"Wrong laboratory APK SHA256")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--serial",required=True)
    p.add_argument("--apk",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(),"Report must be new")
        validate_apk(a.apk)
        result=inspect(adb_reader(a.serial))
        result["serial_sha256"]=hashlib.sha256(a.serial.encode()).hexdigest()
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(result,f,indent=2);f.write("\n")
        if not result["eligible_for_separate_lab_review"]:
            p.exit(1,"BLOCKED: isolated lab device is not eligible\n")
        print("PASS read-only device eligibility; no runtime or physical certification")
    except (OSError,ValueError,subprocess.SubprocessError) as e:
        p.exit(2,"Device preflight blocked: "+str(e)+"\n")
if __name__=="__main__":main()
