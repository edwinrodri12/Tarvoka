"""Replay archived native Android live-board evidence, not a new device run."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
from review_m03_cross_proof import need, read_zip, digest, commit
from verify_m03_android_live_board import audit as audit_runtime, FRAMES
from prepare_m03_android_live_board import prepare, authored_revision

PKG="com.edwinrodri12.tarvoka.m03liveboardqa"
APK="build/TARVOKA-m03-live-board-qa.apk"
PASS="PASS M03 actual Android immersive board: seven ADB taps, preview/cancel, exact move/combat and natural wreck completion"
SOURCES={
    "tests/android_m03_live_board/runner.gd","tests/android_m03_live_board/runner.tscn",
    "tools/qa/m03_android_live_board.sh","tools/verify_m03_android_live_board.py",
    "scripts/ui/M03CorvetteV1.gd","scripts/ui/M03BattleReceiptsV1.gd",
    "scripts/ui/M03BattleMotionV1.gd","scripts/ui/Battle3DMapView.gd",
    "scripts/ui/Battle3DOrders.gd","scripts/ui/TouchBoard.gd",
    "scripts/ui/BattleTerrain3D.gd","scripts/core/BattleSession.gd",
    "scripts/core/UnitRoles.gd","project.godot","export_presets.cfg",
}
REPLAY={"adb-taps.txt","runtime/receipt.json"}|{"runtime/"+n+".png" for n in FRAMES}|{f"requests/step_{i:02d}.json" for i in range(7)}|{f"requests/step-{i}-screen.png" for i in range(7)}

def sha(data): return hashlib.sha256(data).hexdigest()

def manifest(raw, expected):
    rows={}
    for line in raw.decode().splitlines():
        m=re.fullmatch(r"([0-9a-f]{64}) [ *](.+)",line)
        need(m is not None,"invalid SHA line")
        value,name=m.groups()
        need(name in expected and name not in rows,"duplicate or unexpected SHA path")
        rows[name]=value
    need(set(rows)==expected,"incomplete SHA manifest")
    return rows

def device(a):
    def txt(n): return a[n].decode()
    need(txt("device_sdk.txt").strip()=="33" and "x86_64" in txt("device_abis.txt").strip().split(","),"Android API/ABI")
    need("package:"+PKG not in txt("initial-packages.txt").splitlines() and "Success" in txt("install.txt").splitlines(),"fresh install")
    need(txt("immersive-confirmation.txt").strip()=="confirmed","immersive tutorial disabled")
    need("package: name='"+PKG+"' versionCode='1'" in txt("badging.txt"),"APK identity")
    entries=txt("entries.txt").splitlines()
    need("lib/x86_64/libgodot_android.so" in entries and not any(re.match(r"lib/(arm64-v8a|armeabi-v7a|x86)/",p) for p in entries),"APK ABI")
    need("certificate SHA-256 digest:" in txt("signing.txt"),"signature receipt")
    log=txt("runtime-logcat.txt")
    need("M03_ANDROID_LIVE_BOARD_PASS" in log and not re.search(r"M03_ANDROID_LIVE_BOARD_FAIL|FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|M03_ANDROID_QA_CHECK:",log,re.I),"runtime pass/fail")
    return manifest(a["apk.sha256"],{APK})[APK]

def verify_report(raw,expected):
    lines=raw.decode().splitlines()
    need(len(lines)==2 and lines[1]==PASS,"report inventory")
    need(json.loads(lines[0])==expected,"report differs from independent replay")

ADAPTER="tools/prepare_m03_android_live_board.py"
GENERATED={"qa_android_m03_live_board/runner.gd","qa_android_m03_live_board/runner.tscn"}
STAGED={"adapter.sha256","generated.sha256","expected-revision.txt"}

def staged_revision(a,source):
    found=STAGED.intersection(a)
    if not found:
        return "1.39",None
    need(found==STAGED,"incomplete staged runner evidence")
    adapter=manifest(a["adapter.sha256"],{ADAPTER})
    expected=adapter[ADAPTER]
    need(sha((source/ADAPTER).read_bytes())==expected,"original adapter source hash")
    # Require the replay implementation to be the same deterministic adapter.
    need(sha(Path(__file__).with_name("prepare_m03_android_live_board.py").read_bytes())==expected,"replay adapter differs")
    revision=authored_revision((source/"scripts/ui/M03CorvetteV1.gd").read_text())
    need(a["expected-revision.txt"]==(revision+"\n").encode(),"independent authored revision receipt")
    generated=manifest(a["generated.sha256"],GENERATED)
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        need(prepare(source/"scripts/ui/M03CorvetteV1.gd",
                     source/"tests/android_m03_live_board/runner.gd",
                     source/"tests/android_m03_live_board/runner.tscn",
                     root/"qa_android_m03_live_board",root/"revision.txt")==revision,"staged revision replay")
        for path,h in generated.items():
            need(sha((root/path).read_bytes())==h,"generated runner SHA "+path)
        need((root/"revision.txt").read_bytes()==a["expected-revision.txt"],"regenerated revision receipt")
    return revision,dict(adapter_sha256=expected,generated_sha256=generated,revision=revision)

def audit(path,expected_sha,source,expected_commit):
    need(digest(expected_sha) and sha(path.read_bytes())==expected_sha,"archive SHA256")
    a=read_zip(path)
    actual=subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,text=True).strip()
    need(commit(expected_commit) and actual==expected_commit and a["source_commit.txt"].decode().strip()==actual,"source commit")
    rows=manifest(a["source.sha256"],SOURCES)
    for name,value in rows.items():
        need(sha((source/name).read_bytes())==value,"source hash "+name)
    revision,staged=staged_revision(a,source)
    apk=device(a)
    need({n for n in a if n.startswith(("runtime/","requests/"))}==REPLAY-{"adb-taps.txt"},"exact request and runtime inventory")
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        for name in REPLAY:
            target=root/name
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(a[name])
        result=audit_runtime(root,revision)
    verify_report(a["independent.json.log"],result)
    report=dict(archive_sha256=expected_sha,source_commit=actual,source_files=len(rows),device_api=33,device_abi="x86_64",apk_sha256_receipt=apk,apk_bytes_included=False,device_screenshots=7,report=result)
    if staged is not None:
        report["staged_runner"]=staged
    return report

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path)
    p.add_argument("--sha",required=True)
    p.add_argument("--source",required=True,type=Path)
    p.add_argument("--commit",required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.archive,a.sha,a.source,a.commit),sort_keys=True))
    print("PASS exact M03 live board archive: 15 sources, seven device screenshots, five map renders, native events and exact independent report")
