"""Authenticate the unified HomeMenu candidate and retain the pre-runtime failure boundary."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path

APK="TARVOKA-playable-emulator-qa.apk"
HEADS=("276513c049cc69fc052e287a032145b5cfaacff4","d1424add7fed7a0fb797458dbc6b39fd85157a3f")
APKS=("dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1","dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76")
PINS=(("e8f080990e6caeffc29e697d27ae1a862914c0a382f0ea6db49b841e01abc2d0",8),
      ("6a761c620fba7fe41aa50af38d9cee2ffd6b29380d509c54a0bdc44107ce3a2e",8),
      ("bf30d36574e26690d60daa6a564a1a397e4b51d6adb115bed8abe021e8de3f62",27),
      ("ea02ee4e4026791b003b0002f86276c3b71b4c0050d377dcb5848629d75a4fa9",28),
      ("d74d92ccd32ebbae15bb24a8c0d06c56b354c4483c79a673c9135c6386ce429c",7))
SOURCE_DELTA={"scripts/ui/HomeMenu.gd","tools/qa/android_pending_order_trial.py"}
STACK_ADDITIONS={".github/workflows/api36-consolidated-home-safe-layout.yml",
                 ".github/workflows/api36-unified-safe-home-tactical.yml","scripts/ui/HomeMenu.gd",
                 "tests/test_mobile_safe_home_layout.gd","tools/qa/android_safe_home_visual.py"}
CORE=("assets/scripts/ui/Main.gdc","assets/_cl_","AndroidManifest.xml","resources.arsc",
      "classes.dex","classes2.dex","classes3.dex","lib/x86_64/libgodot_android.so","lib/x86_64/libc++_shared.so")
RECEIPTS=("api36-back-bridge.java","api36-export-presets.cfg","api36-config.gradle",
          "api36-manifest.txt","api36-safe-insets-preparation.json","badging.txt")
HOME_LOG=("PASS home safe margins: eight emblems, Continue, asymmetric cutout, exact reversible layout and no double inset",
          "PASS Main home safe layout preserves viewport, board, navigation and battle state")

def need(ok,message):
    if not ok:raise ValueError(message)

def sha(raw):return hashlib.sha256(raw).hexdigest()

def open_archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z

def manifest(raw):
    result={}
    for line in raw.decode().splitlines():
        m=re.fullmatch(r"([0-9a-f]{64})  ([A-Za-z0-9_./-]+)",line)
        need(m and m[2] not in result,"Invalid declared source inventory")
        result[m[2]]=m[1]
    need(len(result)==103,"Wrong declared source count")
    return result

def apk_hashes(raw):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist()))==1447 and z.testzip() is None,"APK inventory/CRC mismatch")
        return {n:sha(z.read(n)) for n in z.namelist()}

def audit(paths):
    need(len(paths)==5,"Five exact archives required")
    a,b,x,y,f=[open_archive(p,pin) for p,pin in zip(paths,PINS)]
    try:
        for package,build,head,apk in ((a,x,HEADS[0],APKS[0]),(b,y,HEADS[1],APKS[1])):
            need(package.read("source_commit.txt").decode().strip()==build.read("source_commit.txt").decode().strip()==head,"Source commit mismatch")
            need(sha(package.read(APK))==apk==package.read("apk.sha256").decode().split()[0]==build.read("apk.sha256").decode().split()[0],"APK digest mismatch")
            need(package.read("main-source.sha256")==build.read("main-source.sha256"),"Build source manifest mismatch")
            sign=build.read("api36-signature.txt").decode()
            need(sign.startswith("Verifies\n") and all(f"Verified using {v} scheme (" in sign for v in ("v1","v2","v3")) and all(re.search(r"Verified using "+v+r" scheme .*: true",sign) for v in ("v1","v2","v3")),"Archived signature verification absent")
        sa,sb=map(manifest,(a.read("main-source.sha256"),b.read("main-source.sha256")))
        need(set(sa)==set(sb) and {k for k in sa if sa[k]!=sb[k]}==SOURCE_DELTA,"Unexpected declared source delta")
        old=set(x.read("nav-source-delta.txt").decode().splitlines())
        new=set(y.read("nav-source-delta.txt").decode().splitlines())
        need(len(old)==24 and len(new)==29 and new-old==STACK_ADDITIONS and not old-new,"Unexpected candidate stack delta")
        refs={}
        for name in ("battle-reference","pending-reference"):
            raw=a.read(name+".json");digest=sha(raw)
            need(raw==b.read(name+".json") and a.read(name+".sha256").decode().split()[0]==b.read(name+".sha256").decode().split()[0]==digest,"Reference changed")
            refs[name]=digest
        need(all(x.read(n)==y.read(n) for n in RECEIPTS),"Native build receipt changed")
        p,q=map(apk_hashes,(a.read(APK),b.read(APK)))
        need(set(p)==set(q),"APK member inventory changed")
        changed={k for k in p if p[k]!=q[k]}
        outside=sorted(k for k in changed if not k.startswith("assets/"))
        need(len(changed)==607 and outside==["META-INF/ANDROIDD.RSA","META-INF/ANDROIDD.SF","META-INF/MANIFEST.MF"],"Unexpected packaged binary delta")
        need(all(p[k]==q[k] for k in CORE),"Core/native/DEX changed")
        need("assets/scripts/ui/HomeMenu.gdc" in changed,"HomeMenu not changed in package")
        log=y.read("safe-home-headless.log").decode()
        need("Godot Engine v4.3.stable.official.77dcf97d8" in log and all(s in log.splitlines() for s in HOME_LOG),"Missing exact headless home receipts")
        # This runtime artifact is only a preflight archive. No device logs,
        # screenshots or pending-order receipt are present. Absence is not
        # a negative verdict on the game, but it cannot certify runtime.
        prefix="pending_orders/"
        names={"harness.sha256","apk.sha256","harness_commit.txt","main-source.sha256","pending-reference.json","pending-reference.sha256","source_commit.txt"}
        need(set(f.namelist())=={prefix+n for n in names},"Unexpected preflight evidence inventory")
        for n in names-{"harness.sha256","harness_commit.txt"}:
            need(f.read(prefix+n)==b.read(n),"Preflight/build provenance mismatch")
        need(f.read(prefix+"harness_commit.txt").decode().strip()==HEADS[1],"Wrong preflight harness")
        return {"scope":"exact unified build and incomplete runtime preflight only","source_commits":list(HEADS),"apk_sha256":list(APKS),
                "declared_sources":103,"declared_changed_paths":sorted(SOURCE_DELTA),"stack_added_paths":sorted(STACK_ADDITIONS),
                "references_identical":refs,"apk_members_each":1447,"apk_changed_members":607,"recompiled_assets_changed":604,
                "external_changed_members":outside,"identical_core_members":{k:q[k] for k in CORE},
                "native_build_receipts_identical":list(RECEIPTS),"archived_headless_home_receipts":list(HOME_LOG),
                "archived_signature_verification_present":True,"preflight_files":len(names),"runtime_receipt_present":False,
                "emulator_execution_certified":False,"all_asset_bytes_identical":False,"full_ui_certified":False,
                "hardware_certified":False,"production_approved":False}
    finally:
        for z in (a,b,x,y,f):z.close()

if __name__=="__main__":
    print(json.dumps(audit(sys.argv[1:]),indent=2))
