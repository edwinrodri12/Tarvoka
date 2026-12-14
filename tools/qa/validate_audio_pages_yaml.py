#!/usr/bin/env python3
"""Validate the exact large workflow before trying to allocate a runner."""
from pathlib import Path
import yaml

class UniqueLoader(yaml.BaseLoader):
    pass

def mapping(loader, node, deep=False):
    out={}
    for k,v in node.value:
        key=loader.construct_object(k,deep=deep)
        if key in out:
            raise ValueError("duplicate YAML key: "+str(key))
        out[key]=loader.construct_object(v,deep=deep)
    return out
UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG,mapping)
p=Path(".github/workflows/tarvoka-3d-pages.yml")
raw=p.read_bytes()
assert len(raw)<=505000, len(raw)
workflow=yaml.load(raw.decode("utf-8"),Loader=UniqueLoader)
assert set(workflow["jobs"])=={"build","deploy"}
branch="qa/sfx-web-reconcile-20261214"
assert branch in workflow["on"]["push"]["branches"]
assert "qa/audio-naval-pages-launch.json" in workflow["on"]["push"]["paths"]
assert "startsWith(github.event.head_commit.message, 'qa(audio-pages): launch exact')" in workflow["jobs"]["build"]["if"]
assert "github.ref != 'refs/heads/"+branch+"'" in workflow["jobs"]["deploy"]["if"]
assert "tarvoka-audio-naval-web-isolated-preview" in workflow["concurrency"]["group"]
steps=workflow["jobs"]["build"]["steps"]
assert any("verify_audio_pages_launch.py" in s.get("run","") for s in steps)
for job in workflow["jobs"].values():
    ids=[s["id"] for s in job["steps"] if "id" in s]
    assert len(ids)==len(set(ids)), "duplicate step ID"
print(f"PASS Pages strict YAML, unique keys, exact branch isolation and workflow size {len(raw)} bytes")
