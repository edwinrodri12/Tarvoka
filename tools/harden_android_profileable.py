#!/usr/bin/env python3
"""Remove only the stock Godot shell-profileable declaration from a
disposable release template. No provider/path or navigation policy change.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

from audit_api36_manifest import ANDROID, xml, need

TOOLS="{http://schemas.android.com/tools}"
EXPECTED={ANDROID+"shell":"true",ANDROID+"enabled":"true",TOOLS+"targetApi":"29"}
# Exact upstream formatting is not a requirement, but attribute structure is.
BLOCK=re.compile(rb"(?m)^[ \t]*<profileable(?=\s)[^<>]*/>[ \t]*\r?\n")


def strip_profileable(data):
    before=xml(data)
    need(before.tag=="manifest" and len(before.findall("application"))==1,"Wrong Android manifest")
    app=before.find("application")
    nodes=app.findall("profileable")
    need(len(nodes)==1 and len(list(before.iter("profileable")))==1,"Expected one stock profileable declaration")
    node=nodes[0]
    need(node.attrib==EXPECTED and not list(node) and not (node.text or "").strip(),
         "Unexpected profileable declaration; review rather than rewrite")
    result,count=BLOCK.subn(b"",data)
    need(count==1,"Unable to remove exactly one source block")
    # Confirm semantic identity of everything except that one element.
    app.remove(node)
    after=xml(result)
    need(ET.tostring(before)==ET.tostring(after) or semantic(before)==semantic(after),
         "Unrelated manifest content changed")
    need(not list(after.iter("profileable")),"Profiling declaration remains")
    return result


def semantic(node):
    return (node.tag,tuple(sorted(node.attrib.items())),(node.text or "").strip(),
            tuple(semantic(x) for x in node))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--manifest",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        need(a.manifest.parts[-3:]==("android","build","AndroidManifest.xml") and
             a.manifest.is_file() and not a.manifest.is_symlink(),"Require disposable Android template manifest")
        need(not a.out.exists() and not a.out.is_symlink() and a.out.resolve()!=a.manifest.resolve(),
             "Receipt must be new")
        original=a.manifest.read_bytes()
        need(0<len(original)<=1024*1024,"Invalid template size")
        modified=strip_profileable(original)
        receipt={"scope":"isolated_template_profileable_removal_only",
                 "removed":"application/profileable","before_sha256":hashlib.sha256(original).hexdigest(),
                 "after_sha256":hashlib.sha256(modified).hexdigest(),
                 "provider_policy_changed":False,"production_approved":False}
        a.manifest.write_bytes(modified)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(receipt,f,indent=2);f.write("\n")
        print("PASS exact stock profileable removal; actual packaged manifest still requires verification")
    except (OSError,ValueError,TypeError,ET.ParseError) as e:
        p.exit(1,"Manifest hardening blocked: "+str(e)+"\n")


if __name__=="__main__":
    main()
