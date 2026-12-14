#!/usr/bin/env python3
"""Identify selected base by compiled manifest semantics, not bundletool filenames."""
import argparse
import hashlib
import json
from pathlib import Path
import re

from audit_api36_manifest import aapt_tree, attr, boolean, need, paths

PACKAGE="com.edwinrodri12.tarvoka.api36releaseqa"


def manifest(raw):
    root=aapt_tree(raw)
    need(root.tag=="manifest" and root.get("package")==PACKAGE,"Wrong selected package")
    need(not list(root.iter("profileable")),"Unexpected profileable declaration")
    need(not any(x.tag.startswith("uses-permission") or x.tag in ("permission","permission-group","permission-tree")
                 for x in root),"Unexpected explicit permission declaration")
    apps=root.findall("application")
    need(len(apps)<=1,"Duplicate application")
    for app in apps:
        for name in ("debuggable","testOnly","profileableByShell"):
            need(boolean(app,name,False) is False,"Unexpected enabled "+name)
    version=attr(root,"versionCode")
    need(version is not None and version.isdecimal() and int(version)>0,"Invalid version code")
    split=root.get("split")
    need(split is None or re.fullmatch(r"[A-Za-z0-9_.-]+",split),"Invalid split ID")
    if split is None:
        sdk=root.findall("uses-sdk")
        need(len(sdk)==len(apps)==1 and attr(sdk[0],"minSdkVersion")=="21"
             and attr(sdk[0],"targetSdkVersion")=="36","Wrong base SDK or application")
        providers=[x for x in apps[0].findall("provider") if attr(x,"name")=="androidx.core.content.FileProvider"]
        need(len(providers)==1 and boolean(providers[0],"exported") is False
             and boolean(providers[0],"grantUriPermissions") is True
             and attr(providers[0],"authorities")==PACKAGE+".fileprovider","Wrong base provider policy")
    return {"split":split,"version_code":int(version),"manifest_sha256":hashlib.sha256(raw).hexdigest()}


def identify(rows):
    need(0<len(rows)<=100,"Invalid selection size")
    reports={n:manifest(raw) for n,raw in sorted(rows.items())}
    ids=[x["split"] for x in reports.values()]
    need(ids.count(None)==1 and len(ids)==len(set(ids)),"Missing/ambiguous base or duplicate split ID")
    need(len({x["version_code"] for x in reports.values()})==1,"Split version mismatch")
    return next(n for n,v in reports.items() if v["split"] is None),reports


def provider(raw):
    result=paths(aapt_tree(raw))
    expected=[{"type":"files-path","name":"exports","path":"exports/","broad_scope_review":False}]
    need(result==expected,"Wrong restricted provider path")
    return result


def load(directory):
    files=sorted(directory.glob("*.apk-manifest.txt"))
    need(all(p.is_file() and not p.is_symlink() and 0<p.stat().st_size<=2*1024*1024 for p in files),"Invalid manifest evidence")
    return {p.name.removesuffix("-manifest.txt"):p.read_bytes() for p in files}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory",type=Path,required=True)
    p.add_argument("--provider",type=Path)
    p.add_argument("--out",type=Path)
    a=p.parse_args()
    try:
        base,rows=identify(load(a.directory))
        if a.provider is None:
            need(a.out is None,"Provider required for report")
            print(base)
            return
        need(a.out is not None,"Output required")
        result={"scope":"exact_selected_manifest_security_only","base_apk":base,"manifests":rows,
                "provider_paths":provider(a.provider.read_bytes()),"profileable":False,"debuggable":False,
                "explicit_permissions":[],"runtime_certified":False,"production_approved":False}
        with a.out.open("x",encoding="utf-8") as f:json.dump(result,f,indent=2);f.write("\n")
        print("PASS selected manifests and restricted provider policy")
    except (OSError,ValueError,TypeError) as e:p.exit(1,"Selected manifest audit blocked: "+str(e)+"\n")

if __name__=="__main__":main()
