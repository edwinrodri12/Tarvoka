#!/usr/bin/env python3
"""Download only the exact successful combined APK artifact named by a launch."""
import hashlib
import json
import os
import re
import subprocess
import sys
import zipfile
from pathlib import Path, PurePosixPath


APK_NAME="TARVOKA-combined-audio-x86_64.apk"

def read_hashes(path):
    rows={}
    for line in path.read_text().splitlines():
        m=re.fullmatch(r"([0-9a-f]{64})  ([A-Za-z0-9_./-]+)",line)
        if not m:
            raise ValueError("invalid checksum line: "+line)
        digest,name=m.groups()
        p=PurePosixPath(name)
        if p.is_absolute() or ".." in p.parts or str(p)!=name or name in rows:
            raise ValueError("unsafe or duplicate checksum path: "+name)
        rows[name]=digest
    if not rows:
        raise ValueError("empty checksum manifest")
    return rows

def verify_package_receipt(root):
    rows=read_hashes(root/"apk.sha256")
    if set(rows)!={APK_NAME}:
        raise ValueError("checksum must identify exactly the selected APK")
    if hashlib.sha256((root/APK_NAME).read_bytes()).hexdigest()!=rows[APK_NAME]:
        raise ValueError("APK digest mismatch")

def verify_reference_sources(package,reference):
    apk=read_hashes(package/"source.sha256")
    native=read_hashes(reference/"main-source.sha256")
    required={"project.godot","scenes/Main.tscn","scripts/ui/Main.gd",
              "scripts/ui/TouchBoard.gd","scripts/ui/SettingsHomeScreen.gd",
              "scripts/ui/M06SubmarineV1.gd","scripts/ui/M06BattleActionsV1.gd",
              "scripts/audio/AudioPreferencesV2.gd","scripts/audio/AudioDirector.gd",
              "scripts/audio/SfxMixerV1.gd"}
    audio={p for p in apk if p.startswith("scripts/audio/") and p.endswith(".gd")}
    music={p for p in apk if p.startswith("assets/audio/v1/") and p.endswith(".wav")}
    if len(music)!=12 or not required<=set(native) or not (audio|music)<=set(native):
        raise ValueError("incomplete exact reference audio/game source coverage")
    if any(apk.get(p)!=digest for p,digest in native.items()):
        raise ValueError("native reference differs from APK source manifest")
    print("PASS exact native/APK source hash parity: "+str(len(native))+" files")

def extract_immutable_apk(archive,root):
    """The V4 sidecar belongs to incremental installation, which QA disables.
    Whole archive hash is verified before this function; preserve the APK bytes.
    """
    expected={APK_NAME,"apk.sha256","source-commit.txt","source.sha256"}
    sidecar=APK_NAME+".idsig"
    with zipfile.ZipFile(archive) as z:
        names=z.namelist()
        if len(names)!=len(set(names)) or not expected<=set(names)<=expected|{sidecar} or z.testzip() is not None:
            raise ValueError("unexpected immutable APK archive inventory")
        if sidecar in names:
            info=z.getinfo(sidecar)
            if not 4<info.file_size<=2*1024*1024 or z.read(sidecar)[:4]!=b"\x02\0\0\0":
                raise ValueError("unexpected Android v4 signature sidecar")
            print("Archived v4 sidecar SHA256:",hashlib.sha256(z.read(sidecar)).hexdigest(),"(not used for nonincremental install)")
        for name in sorted(expected):
            (root/name).write_bytes(z.read(name))

def read_launch(path):
    launch=json.loads(path.read_text())
    assert set(launch)=={"source_commit","apk"}
    source=launch["source_commit"]
    apk=launch["apk"]
    assert re.fullmatch("[0-9a-f]{40}",source)
    assert set(apk)=={"run_id","artifact_id","head_sha","zip_sha256"}
    assert apk["head_sha"]==source
    assert all(type(apk[k]) is int and apk[k]>0 for k in ("run_id","artifact_id"))
    assert re.fullmatch("[0-9a-f]{64}",apk["zip_sha256"])
    return launch

def main():
    launch=read_launch(Path("qa/combined-audio-touch-launch.json"))
    source=launch["source_commit"]; row=launch["apk"]
    base="repos/edwinrodri12/Tarvoka/actions"
    run=json.loads(subprocess.check_output(["gh","api",base+"/runs/"+str(row["run_id"])]))
    assert run["status"]=="completed" and run["conclusion"]=="success"
    assert run["head_sha"]==source and run["name"]=="TARVOKA combined naval audio native game and dual ABI immutable APK"
    artifact=json.loads(subprocess.check_output(["gh","api",base+"/artifacts/"+str(row["artifact_id"])]))
    assert artifact["name"]=="tarvoka-combined-audio-x86_64-immutable" and not artifact["expired"]
    assert artifact["workflow_run"]["id"]==row["run_id"] and artifact["digest"]=="sha256:"+row["zip_sha256"]
    if "--download" in sys.argv:
        root=Path("inputs/apk"); root.mkdir(parents=True,exist_ok=True)
        archive=root.parent/"apk.zip"
        with archive.open("wb") as f:
            subprocess.run(["gh","api",base+"/artifacts/"+str(row["artifact_id"])+"/zip"],stdout=f,check=True)
        assert hashlib.sha256(archive.read_bytes()).hexdigest()==row["zip_sha256"]
        extract_immutable_apk(archive,root)
        assert (root/"source-commit.txt").read_text().strip()==source
        verify_package_receipt(root)
        if "--verify-reference" in sys.argv:
            verify_reference_sources(root,Path("inputs/reference"))
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"],"a") as f:
            f.write("source="+source+"\n")
    print("PASS exact approved combined APK identity "+source)
if __name__=="__main__":
    main()
