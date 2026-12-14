#!/usr/bin/env python3
"""Install one experimental v2 plugin into the isolated Android template."""
import argparse
import hashlib
import json
import os
import re
import stat
import tempfile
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


def install(project, out):
    """Install on a disposable template; rollback owned files on ordinary errors.

    The manifest is the final commit point. This is not a multi-file crash
    recovery protocol; interrupting the process with SIGKILL requires a fresh
    isolated template, as before.
    """
    project = Path(project).resolve(strict=True)
    root = project/"android/build"
    manifest = root/"AndroidManifest.xml"
    dest = root/"src/com/godot/game/TarvokaSafeInsets.java"
    source = project/"tools/android/TarvokaSafeInsets.java"
    out = Path(out).absolute()
    # No symlink redirections in the template or the plugin source.
    for path in (manifest, dest, source):
        require(path.resolve() == path, "Unsafe template path: "+str(path))
    require(manifest.is_file() and source.is_file() and dest.parent.is_dir(),
            "Unexpected template state")
    require(not os.path.lexists(dest) and not os.path.lexists(out),
            "Adapter or evidence already exists")
    require(out.parent.is_dir() and out.resolve() != dest and
            out.resolve() != manifest and out.resolve() != source,
            "Invalid evidence destination")
    before = manifest.read_bytes()
    after = patch(before)
    java = source.read_bytes()
    require(bool(java), "Empty adapter source")
    sha = lambda b: hashlib.sha256(b).hexdigest()
    receipt = (json.dumps({"scope":"api36_safe_hud_experiment","plugin":NAME,"class":CLASS,
              "source_sha256":sha(java),"manifest_before":sha(before),
              "manifest_after":sha(after),"production_approved":False},indent=2)+"\n").encode("utf-8")
    owned = []
    staged = None
    committed = False

    def create(path, data):
        # Exclusive creation prevents overwriting a concurrent candidate.
        with path.open("xb") as stream:
            owned.append(path)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())

    try:
        # Stage a complete replacement next to the original; retain its mode.
        with tempfile.NamedTemporaryFile(dir=manifest.parent,
                                         prefix=".safe-insets-", delete=False) as stream:
            staged = Path(stream.name)
            os.fchmod(stream.fileno(), stat.S_IMODE(manifest.stat().st_mode))
            stream.write(after)
            stream.flush()
            os.fsync(stream.fileno())
        create(dest, java)
        create(out, receipt)
        require(manifest.read_bytes() == before, "Manifest changed while preparing adapter")
        # Commit only after both auxiliary outputs exist and are durable.
        os.replace(staged, manifest)
        committed = True
    finally:
        if not committed:
            for path in reversed(owned):
                path.unlink(missing_ok=True)
        if staged is not None:
            staged.unlink(missing_ok=True)
    return json.loads(receipt)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    install(a.project,a.out)
    print("PASS isolated native safe-insets plugin installation; no new permission")


if __name__=="__main__":main()
