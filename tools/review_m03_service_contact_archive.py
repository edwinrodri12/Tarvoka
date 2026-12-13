"""Bind the 24 actual exterior depth rasters to exact source and overlap inventory."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
from review_m03_cross_proof import need, read_zip, digest, commit
from review_m03_service_contact_raster import audit as audit_raster
from prepare_m03_service_contact_markers import prepare

SOURCES={"scripts/ui/M03CorvetteV1.gd","tests/diagnose_m03_service_contact_raster.gd",
         "tools/prepare_m03_service_contact_markers.py","tools/review_m03_service_contact_raster.py"}
FRAMES={f"view-{i:02d}-{tag}.png" for i in range(8) for tag in ("before","contact","positive")}
PASS="PASS independent M03 service contact depth raster audit"
def sha(b):return hashlib.sha256(b).hexdigest()

def manifest(raw):
    result={}
    for line in raw.decode().splitlines():
        m=re.fullmatch(r"([0-9a-f]{64}) [ *](.+)",line)
        need(m is not None,"bad source SHA line")
        h,p=m.groups()
        need(p in SOURCES and p not in result,"unexpected or duplicate source path")
        result[p]=h
    need(set(result)==SOURCES,"missing source")
    return result

def verify_report(raw,result):
    lines=raw.decode().splitlines()
    need(len(lines)==2 and lines[1]==PASS,"report inventory")
    need(json.loads(lines[0])==result,"independent report mismatch")

def audit(archive,archive_sha,inventory,inventory_sha,source,expected_commit):
    need(digest(archive_sha) and sha(archive.read_bytes())==archive_sha,"raster archive SHA256")
    need(digest(inventory_sha) and sha(inventory.read_bytes())==inventory_sha,"geometry archive SHA256")
    a=read_zip(archive); g=read_zip(inventory)
    actual=subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,text=True).strip()
    need(commit(expected_commit) and actual==expected_commit==a["checkout.txt"].decode().strip(),"raster source identity")
    for p,h in manifest(a["source-sha256.txt"]).items():
        need(sha((source/p).read_bytes())==h,"source changed "+p)
    need({k for k in a if k.endswith(".png")}==FRAMES,"exact 24 PNG inventory")
    need("PASS M03 service contact depth:" in a["native.log"].decode() and not re.search(r"SCRIPT ERROR:|ERROR:|Parse Error:",a["native.log"].decode()),"native success")
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        for p in ("triangle-inventory.json","diagnosis.json"):
            (root/p).write_bytes(g[p])
        prepare(root/"triangle-inventory.json",root/"diagnosis.json",root/"markers-replayed.json")
        need((root/"markers-replayed.json").read_bytes()==a["markers.json"],"exact original overlap marker regeneration")
        receipt=json.loads(a["receipt.json"])
        need(receipt["inventory_sha256"]==sha(g["triangle-inventory.json"]),"receipt geometry identity")
        for p in FRAMES|{"receipt.json"}:
            (root/p).write_bytes(a[p])
        result=audit_raster(root)
    verify_report(a["independent.log"],result)
    return dict(source_commit=actual,source_files=len(SOURCES),geometry_archive_sha256=inventory_sha,raster_archive_sha256=archive_sha,marker_sha256=sha(a["markers.json"]),report=result)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path)
    p.add_argument("--archive-sha",required=True)
    p.add_argument("--inventory",type=Path,required=True)
    p.add_argument("--inventory-sha",required=True)
    p.add_argument("--source",type=Path,required=True)
    p.add_argument("--commit",required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.archive,a.archive_sha,a.inventory,a.inventory_sha,a.source,a.commit),sort_keys=True))
    print("PASS M03 exact exterior depth archive: 24 PNGs, eight exact pairs, eight positive controls and original overlap markers")
