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
        with zipfile.ZipFile(archive) as z:
            names=z.namelist()
            assert len(names)==len(set(names)) and z.testzip() is None
            assert all(not PurePosixPath(p).is_absolute() and ".." not in PurePosixPath(p).parts for p in names)
            assert set(names)=={"TARVOKA-combined-audio-x86_64.apk","apk.sha256","source-commit.txt","source.sha256"}, names
            z.extractall(root)
        assert (root/"source-commit.txt").read_text().strip()==source
        subprocess.run(["sha256sum","-c","apk.sha256"],cwd=root,check=True)
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"],"a") as f:
            f.write("source="+source+"\n")
    print("PASS exact approved combined APK identity "+source)
if __name__=="__main__":
    main()
