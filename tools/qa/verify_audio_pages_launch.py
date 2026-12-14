#!/usr/bin/env python3
"""Fail closed before assembling a branch-only full naval Web preview."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

root=Path(sys.argv[1])
manifest=json.loads((root/"qa/audio-naval-pages-launch.json").read_text())
def git(*args):
    return subprocess.check_output(["git","-C",str(root),*args],text=True).strip()
assert manifest["schema"]==1 and manifest["public_deploy"] is False
assert os.environ["GITHUB_REF"]=="refs/heads/"+manifest["qa_branch"]
assert git("rev-parse","HEAD")==os.environ["GITHUB_SHA"], "wrong preview source checkout"
assert manifest["qa_branch"]=="qa/sfx-web-reconcile-20261214"
expected=["scripts","assets","scenes","tests","project.godot","export_presets.cfg","tools/check_m02_studio.cjs","tools/check_m02_studio_pause.cjs","tools/check_m06_studio.cjs","tools/naval_pause_audio.cjs","tools/studio_sfx_web_probe.cjs","tools/studio_sfx_web_worklet.cjs","tools/m06_webgl_gate.sh","tools/shared_audio_pages_gate.sh","tools/patch_studio_sfx_overlay.py","tools/shared_studio_navigation.sh","tools/audit_sfx_web_evidence.cjs"]
assert set(manifest["source_objects"])==set(expected)
for p,sha in manifest["source_objects"].items():
    assert re.fullmatch("[0-9a-f]{40}",sha) and git("rev-parse","HEAD:"+p)==sha, p
assert len(manifest["runs"])==3
assert {r["name"] for r in manifest["runs"]}=={
    "TARVOKA M06 native audio receipt isolation",
    "TARVOKA naval native Studio audio pause and exact art regression",
    "TARVOKA Web naval pause audio contract self-tests"}
for r in manifest["runs"]:
    assert type(r["id"]) is int and r["id"]>0
    assert r["head_sha"] in {manifest["validated_runtime"],manifest["validated_web"]}
    got=json.loads(subprocess.check_output(["gh","api",f"repos/edwinrodri12/Tarvoka/actions/runs/{r['id']}"]))
    assert got["status"]=="completed" and got["conclusion"]=="success", r
    assert got["name"]==r["name"] and got["head_sha"]==r["head_sha"], r
print("PASS exact naval Pages launch: native and Web source objects, three successful exact gates, preview only")
