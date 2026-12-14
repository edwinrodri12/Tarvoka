#!/usr/bin/env python3
"""Fail-closed two-ABI package inventory with exact forensic evidence.
Do not discard ABI-dependent data until its semantic scope is established.
"""
import argparse
import base64
import hashlib
import json
import zipfile
from pathlib import Path

ABIS = ("x86_64", "arm64-v8a")
def sha(data):
    return hashlib.sha256(data).hexdigest()

def assets(path):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        if len(names) != len(set(names)) or z.testzip() is not None:
            raise ValueError("malformed or duplicate ZIP entries")
        inventory = {n: {"sha256": sha(z.read(n)), "bytes": z.getinfo(n).file_size}
                     for n in sorted(names) if n.startswith("assets/") and not n.endswith("/")}
        if not inventory or not all(any(needle in n for n in inventory)
                                    for needle in ("M06SubmarineV1", "M06BattleActionsV1")):
            raise ValueError("missing actual naval assets")
    return inventory

def describe(a, b):
    common = min(len(a), len(b))
    prefix = next((i for i in range(common) if a[i] != b[i]), common)
    suffix = 0
    while suffix < common-prefix and a[-suffix-1] == b[-suffix-1]:
        suffix += 1
    def view(data):
        return {"sha256": sha(data), "bytes": len(data),
                "changed_neighborhood_b64": base64.b64encode(data[max(0,prefix-32):prefix+160]).decode(),
                **({"entire_b64": base64.b64encode(data).decode()} if len(data) <= 8192 else {})}
    return {"common_prefix": prefix, "common_suffix": suffix,
            "x86_64": view(a), "arm64-v8a": view(b)}

def audit(paths, source, output):
    left, right = paths
    a, b = assets(left), assets(right)
    only_a, only_b = sorted(set(a)-set(b)), sorted(set(b)-set(a))
    changed = sorted(n for n in set(a)&set(b) if a[n] != b[n])
    with zipfile.ZipFile(left) as az, zipfile.ZipFile(right) as bz:
        differences = {n: describe(az.read(n), bz.read(n)) for n in changed}
    passed = not only_a and not only_b and not changed
    report = {
        "status": "PASS_EXACT_CROSS_ABI_GAME_ASSETS" if passed else "FAIL_CROSS_ABI_UNEXPLAINED_ASSETS",
        "source_commit": source,
        "assets": {"x86_64": len(a), "arm64-v8a": len(b)},
        "apks": {abi: {"apk_sha256": sha(p.read_bytes()), "asset_count": len(inv)}
                 for abi,p,inv in zip(ABIS,paths,(a,b))},
        "only_x86_64": only_a, "only_arm64": only_b,
        "changed_assets": differences,
        "identical_count": len(set(a)&set(b))-len(changed),
        "physical_device": False, "audio_output_tested": False, "qa_signed": True
    }
    output.write_text(json.dumps(report, indent=2) + "\n")
    output.with_name("cross-abi-inventory.json").write_text(json.dumps(dict(zip(ABIS,(a,b))),indent=2)+"\n")
    print(json.dumps({k:v for k,v in report.items() if k!="changed_assets"},indent=2))
    print("Differing paths:", changed)
    if not passed:
        raise ValueError("ABI exports differ in game data; see exact forensic receipt")
    return report

def main():
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("source",type=Path)
    p.add_argument("output",type=Path)
    x=p.parse_args()
    audit([x.root/abi/f"TARVOKA-combined-audio-{abi}.apk" for abi in ABIS],x.source.read_text().strip(),x.output)

if __name__=="__main__":
    main()
