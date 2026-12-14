#!/usr/bin/env python3
"""Identify selected base by compiled manifest semantics, not bundletool filenames."""
import argparse
import hashlib
import json
from pathlib import Path
import re

from audit_api36_manifest import aapt_tree, attr, boolean, need, paths, DIST

PACKAGE="com.edwinrodri12.tarvoka.api36releaseqa"
BACK_KEY="{http://schemas.android.com/apk/res/android}enableOnBackInvokedCallback"


def manifest(raw):
    root=aapt_tree(raw,allow_distribution=True)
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
    else:
        need(len(apps)==1 and not list(apps[0]) and boolean(apps[0],"hasCode",False) is False,"Unexpected executable component in non-base split")
        if split=="installTime":
            modules=root.findall(DIST+"module")
            need(len(modules)==1 and modules[0].get(DIST+"type")=="asset-pack","Wrong install-time module")
            m=modules[0];f=m.findall(DIST+"fusing");d=m.findall(DIST+"delivery")
            need(len(m)==2 and len(f)==len(d)==1 and f[0].get(DIST+"include")=="true"
                 and len(d[0])==1 and d[0][0].tag==DIST+"install-time","Wrong asset-pack delivery")
            need({x.tag for x in root}=={DIST+"module","application"},"Unexpected asset pack manifest entries")
        else:
            need(split.startswith("config.") and len(root)==1 and root[0].tag=="application","Unexpected configuration split")
    overrides=[x for x in root.iter() if BACK_KEY in x.attrib]
    if split is None:
        need(len(overrides)==1 and overrides[0].tag=="activity"
             and attr(overrides[0],"name")=="com.godot.game.GodotApp"
             and boolean(overrides[0],"enableOnBackInvokedCallback") is True,
             "Missing or unexpected launcher-only modern Back flag")
        need(overrides[0] in apps[0].findall("activity"),"Back override outside base application")
    else:need(not overrides,"Unexpected Back flag in non-base split")
    return {"split":split,"version_code":int(version),"manifest_sha256":hashlib.sha256(raw).hexdigest(),
            "launcher_back_bridge":split is None}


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
