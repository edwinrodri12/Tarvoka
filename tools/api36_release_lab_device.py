#!/usr/bin/env python3
"""Read-only preflight for the exact combined non-debug API36 lab APK."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from android_16k_device_preflight import adb_reader, require

PACKAGE="com.edwinrodri12.tarvoka.api36releaseqa"
PRODUCTION="com.edwinrodri12.tarvoka"
CANDIDATE="f4bb8d4309e07d7a1450604fdeb661fb7ab3d14f97b1af34808f6b4b08ab6733"
SOURCE="081de3e744a595692efd05018f44920886e4c38c"

def registered(run):
    current=run("shell","am","get-current-user")
    inventory=run("shell","pm","list","users")
    users=re.findall(r"(?m)^\s*UserInfo\{(\d+):",inventory)
    require(inventory.startswith("Users:") and len([l for l in inventory.splitlines()[1:] if l.strip()])==len(users),"Unexpected user inventory row")
    require(current.isdecimal() and users and current in users and len(users)==len(set(users)),
            "Cannot establish Android user inventory")
    matches={p:[] for p in (PACKAGE,PRODUCTION)}
    for user in users:
        # Android package filtering is substring-based, so compare full IDs.
        raw=run("shell","pm","list","packages","--user",user,"-u",PRODUCTION)
        require(all(re.fullmatch(r"package:[A-Za-z0-9_.]+",x) for x in raw.splitlines()),
                "Unexpected package listing")
        for p in matches:
            if "package:"+p in raw.splitlines():matches[p].append(user)
    require(run("shell","pm","list","users")==inventory and run("shell","am","get-current-user")==current,"Android user state changed")
    return current,len(users),matches

def capability(run):
    require(run("get-state")=="device","ADB device unavailable")
    require(run("shell","getconf","PAGE_SIZE")=="16384","Lab requires a 16KiB shell")
    require(run("shell","uname","-m")=="aarch64","Not native ARM64")
    abis=run("shell","getprop","ro.product.cpu.abilist").split(",")
    require("arm64-v8a" in abis and all(re.fullmatch(r"[A-Za-z0-9_-]+",x) for x in abis),"ARM64 ABI unavailable")
    require(run("shell","getprop","ro.build.version.sdk")=="36","Exact API36 lab required")
    flags=[run("shell","getprop",p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    require(all(v in ("","0","1") for v in flags),"Unknown emulator flags")
    require("1" not in flags,"Emulator flag present; dedicated native lab only")
    return {"sdk":36,"shell_page_size":16384,"machine":"aarch64","abis":abis,"emulator_flag_reported":"1" in flags}

def isolated(run,installed=False):
    caps=capability(run)
    current,count,packages=registered(run)
    require(not packages[PRODUCTION],"Production package registered; refuse lab activity")
    require(packages[PACKAGE]==([current] if installed else []),"Lab registration differs from required isolated state")
    return {**caps,"user":current,"user_count":count,"lab_registered":installed,"source_commit":SOURCE}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--serial",required=True);p.add_argument("--apk",type=Path,required=True);p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(),"Receipt must be new")
        require(a.apk.is_file() and not a.apk.is_symlink() and a.apk.stat().st_size==35272244,"Wrong exact composed laboratory APK size or path")
        require(hashlib.sha256(a.apk.read_bytes()).hexdigest()==CANDIDATE,"Wrong composed release lab APK")
        r=isolated(adb_reader(a.serial))
        r.update(apk_sha256=CANDIDATE,serial_sha256=hashlib.sha256(a.serial.encode()).hexdigest(),
                 runtime_certified=False,device_modified=False,
                 limits=["No device launch or installation.","Shell page size is not proof of app linker mode.",
                         "Absence of emulator flag is not proof of physical hardware."])
        with a.out.open("x",encoding="utf-8") as f:json.dump(r,f,indent=2);f.write("\n")
        print("PASS exact API36 ARM64 laboratory preflight; no device changes")
    except (OSError,ValueError,subprocess.SubprocessError) as e:p.exit(1,"Preflight blocked: "+str(e)+"\n")
if __name__=="__main__":main()
