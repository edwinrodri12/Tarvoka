#!/usr/bin/env python3
"""Install one experimental v2 plugin into the isolated Android template."""
import argparse
import hashlib
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

A="{http://schemas.android.com/apk/res/android}"
NAME="org.godotengine.plugin.v2.TarvokaSafeInsets"
CLASS="com.godot.game.TarvokaSafeInsets"


def require(ok,message):
    if not ok: raise ValueError(message)


def canonical(node):
    return (node.tag,sorted(node.attrib.items()),(node.text or "").strip(),
            [canonical(child) for child in node])


def patch(raw):
    text=raw.decode("utf-8")
    root=ET.fromstring(text)
    app=root.find("application")
    require(app is not None and not any(e.get(A+"name")==NAME for e in root.iter()),
            "Missing application or preexisting adapter")
    closing=list(re.finditer(r"(?m)^([ \t]*)</application>[ \t]*$",text))
    require(len(closing)==1,"Missing unique application closing anchor")
    anchor=closing[0]
    line=anchor.group(1)+"    "
    metadata=line+'<meta-data android:name="'+NAME+'" android:value="'+CLASS+'" />\n'
    out=text[:anchor.start()]+metadata+text[anchor.start():]
    ET.SubElement(app,"meta-data",{A+"name":NAME,A+"value":CLASS})
    require(canonical(root)==canonical(ET.fromstring(out)),"Unexpected manifest delta")
    return out.encode("utf-8")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    root=a.project/"android/build"
    manifest=root/"AndroidManifest.xml"
    dest=root/"src/com/godot/game/TarvokaSafeInsets.java"
    source=a.project/"tools/android/TarvokaSafeInsets.java"
    require(not dest.exists() and manifest.is_file() and dest.parent.is_dir(),"Unexpected template state")
    before=manifest.read_bytes()
    after=patch(before)
    java=source.read_bytes()
    dest.write_bytes(java)
    manifest.write_bytes(after)
    sha=lambda b:hashlib.sha256(b).hexdigest()
    with a.out.open("x") as f:
        json.dump({"scope":"api36_safe_hud_experiment","plugin":NAME,"class":CLASS,
                   "source_sha256":sha(java),"manifest_before":sha(before),
                   "manifest_after":sha(after),"production_approved":False},f,indent=2)
        f.write("\n")
    print("PASS isolated native safe-insets plugin installation; no new permission")


if __name__=="__main__":main()
