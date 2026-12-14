#!/usr/bin/env python3
"""Compare exact Godot resource inventories of audited AAB and APK.
No claim of byte-for-byte equality of regenerated imports or runtime behavior.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import zipfile

REMOVED = {
    "assets/scripts/ui/" + stem + suffix
    for stem in ("M03StudioControlsV1","M03StudioFrameV1","M07StudioControlsV1",
                 "M07StudioFrameV16","G13InspectionStudio","AttackHelicopterNightStudioV144")
    for suffix in (".gdc",".gd.remap")
}
RETAINED = {
    "assets/scripts/ui/" + stem + suffix
    for stem in ("TerrainStudioRoadShore3D","TerrainStudioSnowPaletteV15")
    for suffix in (".gdc",".gd.remap")
}
BASE_SHA = "a0c22b173504f851f736fd141ba412224b450417dcd9ddc6f1660e28e7439a89"
CANDIDATE_SHA = "4dc47250e682aecd24b5f4c46fc6fffecf403e8e9136739fabe6605ae60ba349"


def require(ok,message):
    if not ok:
        raise ValueError(message)


def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""):
            h.update(chunk)
    return h.hexdigest()


def resources(path,prefix,remove_prefix=""):
    result={}
    with zipfile.ZipFile(path) as z:
        entries=z.infolist()
        require(0<len(entries)<=30000 and len({i.filename for i in entries})==len(entries),
                "Invalid or duplicate archive paths")
        require(sum(i.file_size for i in entries)<=1024*1024*1024,"Oversized archive")
        for i in entries:
            name=i.filename.rstrip("/")
            require(name and "\\" not in name and not name.startswith("/") and
                    all(p not in ("",".","..") for p in name.split("/")) and
                    not stat.S_ISLNK(i.external_attr>>16) and not i.flag_bits&1 and
                    i.file_size<=128*1024*1024,"Unsafe archive entry: "+name)
            if i.is_dir() or not name.startswith(prefix):
                continue
            key=name.removeprefix(remove_prefix)
            require(key not in result,"Duplicate resource after normalization")
            result[key]=hashlib.sha256(z.read(i)).hexdigest()
        require(z.testzip() is None,"Corrupt archive")
    return result


def compare(before,after):
    removed=set(before)-set(after)
    added=set(after)-set(before)
    require(removed==REMOVED and not added,
            "Unexpected resource delta: "+repr({"removed":sorted(removed),"added":sorted(added)}))
    require(RETAINED<=set(after),"Runtime terrain helper missing")
    same=sorted(n for n,v in after.items() if before[n]==v)
    changed=sorted(set(after)-set(same))
    return {"scope":"exact_asset_path_delta_not_runtime_equivalence",
            "before_count":len(before),"after_count":len(after),
            "removed":sorted(removed),"added":sorted(added),"retained_runtime_helpers":sorted(RETAINED),
            "identical_bytes":len(same),"changed_paths":changed,
            "runtime_certified":False,"production_approved":False}


def inspect(base,apk):
    require(sha(base)==BASE_SHA and sha(apk)==CANDIDATE_SHA,"Unexpected pinned input package")
    result=compare(resources(base,"installTime/assets/","installTime/"),resources(apk,"assets/"))
    require(result["before_count"]==1338 and result["after_count"]==1326,"Unexpected exact resource count")
    result.update(reference_aab_sha256=BASE_SHA,candidate_apk_sha256=CANDIDATE_SHA)
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("baseline","apk","out"):
        p.add_argument("--"+name,type=Path,required=True)
    a=p.parse_args()
    try:
        r=inspect(a.baseline,a.apk)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(r,f,indent=2);f.write("\n")
        print("PASS exact six studio exclusions; 12 compiled/remap paths only")
    except (OSError,ValueError,zipfile.BadZipFile) as e:
        p.exit(1,"Studio asset delta audit blocked: "+str(e)+"\n")


if __name__=="__main__":
    main()
