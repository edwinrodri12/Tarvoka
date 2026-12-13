"""Replay the existing signed ARM64 APK and its independent identity artifact.

This checks packaging, not ARM64 runtime/device behavior. Compiled scripts are
reported as present, not asserted byte-identical to uncompiled GDScript.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
from zipfile import ZipFile
from audit_android_studio_boundary import inspect
from verify_android_native_elf import verify_apk
from verify_android_debug_identity import build_receipt, require

RUNTIME=["scripts/ui/M03CorvetteV1","scripts/ui/M03BattleReceiptsV1","scripts/ui/M03BattleMotionV1",
         "scripts/ui/Battle3DMapView","scripts/ui/Battle3DOrders","scripts/ui/TouchBoard","scripts/core/BattleSession"]

def sha(data):return hashlib.sha256(data).hexdigest()

def single(archive,digest,name):
    require(sha(archive.read_bytes())==digest,"original artifact SHA256 "+name)
    with ZipFile(archive) as z:
        require(z.testzip() is None and z.namelist()==[name],"exact artifact inventory "+name)
        return z.read(name)

def audit(apk_zip,apk_hash,receipt_zip,receipt_hash,source,sdk,work,expected_commit):
    work.mkdir(exist_ok=True,parents=True)
    actual=subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,text=True).strip()
    require(actual==expected_commit,"original checkout")
    apk=work/"TARVOKA-debug.apk"
    apk.write_bytes(single(apk_zip,apk_hash,"TARVOKA-debug.apk"))
    receipt=json.loads(single(receipt_zip,receipt_hash,"TARVOKA-debug.identity.json"))
    require(receipt["schema"]==2 and receipt["source_commit"]==actual and receipt["run_id"]=="49059223311" and receipt["event"]=="pull_request" and receipt["debug_signing_mode"]=="ephemeral","historical debug identity")
    require(receipt["physical_android_validation"] is False and receipt["apk_sha256"]==sha(apk.read_bytes()),"actual APK receipt hash")
    def command(exe,*args):
        return subprocess.check_output([str(sdk/exe),*map(str,args)],text=True)
    cert=command("apksigner","verify","--print-certs",apk)
    badging=command("aapt","dump","badging",apk)
    xmltree=command("aapt","dump","xmltree",apk,"AndroidManifest.xml")
    env={"TARVOKA_SIGNING_MODE":receipt["debug_signing_mode"],"GITHUB_EVENT_NAME":receipt["event"],
         "GITHUB_RUN_ID":receipt["run_id"],"GITHUB_RUN_ATTEMPT":receipt["run_attempt"]}
    replay=build_receipt(apk,source/"export_presets.cfg",badging,xmltree,cert,env,actual,receipt["certificate_sha256"])
    require(replay==receipt,"exact APK identity replay")
    names=inspect(apk,apk=True)
    native=verify_apk(apk)
    present={}
    with ZipFile(apk) as z:
        for stem in RUNTIME:
            candidates=[stem+ext for ext in (".gd",".gdc",".gde") if stem+ext in names]
            require(len(candidates)==1,"expected production naval runtime script "+stem)
            resource=candidates[0]
            data=z.read("assets/"+resource)
            require(len(data)>0,"empty production script "+resource)
            raw=resource.endswith(".gd")
            if raw:require(data==(source/(stem+".gd")).read_bytes(),"plaintext GDScript identity "+stem)
            present[stem]=dict(resource=resource,sha256=sha(data),bytes=len(data),plaintext_source_verified=raw)
    report=dict(source_commit=actual,apk_sha256=receipt["apk_sha256"],apk_bytes=receipt["apk_bytes"],package=receipt["package"],version=receipt["version_name"],
                abis=receipt["abis"],native_libraries=native,resources=len(names),m03_runtime=present,physical_android_validation=False,
                scope="exact signed debug APK; actual AArch64 ELF, compiled manifest, native and naval resource presence; no device execution")
    return report
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--apk-zip",type=Path,required=True);p.add_argument("--apk-sha",required=True)
    p.add_argument("--receipt-zip",type=Path,required=True);p.add_argument("--receipt-sha",required=True)
    p.add_argument("--source",type=Path,required=True);p.add_argument("--sdk",type=Path,required=True)
    p.add_argument("--work",type=Path,required=True);p.add_argument("--commit",required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.apk_zip,a.apk_sha,a.receipt_zip,a.receipt_sha,a.source,a.sdk,a.work,a.commit),sort_keys=True))
    print("PASS exact ARM64 M03 playable APK packaging audit (no physical device runtime)")
