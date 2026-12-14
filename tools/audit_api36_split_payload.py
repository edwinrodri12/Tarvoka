#!/usr/bin/env python3
"""Read-only audit of an install-time APK split selection, not Play/runtime approval."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile
from collections import Counter

from audit_api36_bundle_payload import inventory, check_native
from prepare_android_api36_lab import checked_entries, need, NATIVE, LAB_ID

BUNDLE_SHA = "4ac73d924bdd8288aff5a05fc76c3cb8e6a54a76b30262149a8ed9f7a8944a8e"
RELEASE_ID = "com.edwinrodri12.tarvoka.api36releaseqa"
RELEASE_NATIVE = {"libgodot_android.so":"c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0",
                  "libc++_shared.so":"77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754"}
PROFILE_PREFIX = "BUNDLE-METADATA/com.android.tools.build.profiles/"
PROFILES = ("baseline.prof", "baseline.profm")


def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""):
            h.update(b)
    return h.hexdigest()


def expected_payload(original):
    install={n.removeprefix("installTime/"):v for n,v in original.items() if n.startswith("installTime/assets/")}
    base={n.removeprefix("base/"):v for n,v in original.items() if n.startswith("base/assets/")}
    need(install and not set(install)&set(base),"Missing/ambiguous bundle assets")
    metadata={n:v for n,v in original.items() if n.startswith(PROFILE_PREFIX)}
    need(not metadata or set(metadata)=={PROFILE_PREFIX+n for n in PROFILES},"Unknown profile metadata")
    profiles={"assets/dexopt/"+n:metadata[PROFILE_PREFIX+n] for n in PROFILES if metadata}
    need(not (set(install)|set(base))&set(profiles),"Profile destination collision")
    return {**base,**install,**profiles}


def compare(original, selections, native=NATIVE):
    expected=expected_payload(original)
    expected_native=check_native(original,"base/lib/",native)
    actual,libs,owners={}, {}, {}
    need(bool(selections),"Empty device split selection")
    for apk,rows in selections.items():
        need("AndroidManifest.xml" in rows,"Missing manifest in "+apk)
        for n,v in rows.items():
            if n.startswith("assets/") or re.fullmatch(r"lib/[^/]+/[^/]+\.so",n):
                need(n not in owners,"Duplicate selected payload path: "+n)
                owners[n]=apk
                (actual if n.startswith("assets/") else libs)[n]=v
    need(actual==expected,"Selected assets mismatch: "+repr({
        "missing":sorted(set(expected)-set(actual))[:10],
        "extra":sorted(set(actual)-set(expected))[:10],
        "changed":sorted(n for n in set(actual)&set(expected) if actual[n]!=expected[n])[:10]}))
    need(libs=={n.removeprefix("base/"):v for n,v in expected_native.items()},"Selected native payload mismatch")
    return {"asset_count":len(actual),"native_count":len(libs),
            "assets_by_apk":dict(sorted(Counter(owners[n] for n in actual).items())),
            "native_owners":{n:owners[n] for n in sorted(libs)}}


def inspect(bundle, apks, selection):
    need(sha(bundle)==BUNDLE_SHA,"Wrong immutable lab bundle")
    with zipfile.ZipFile(bundle) as z:
        original=inventory(z)
    with zipfile.ZipFile(apks) as z:
        entries=checked_entries(z)
        need(z.testzip() is None and "toc.pb" in z.namelist(),"Bad APK set")
        available={hashlib.sha256(z.read(i)).hexdigest():i.filename for i in entries if i.filename.endswith(".apk")}
    selected=list(sorted(selection.glob("**/*.apk")))
    need(0<len(selected)<=100 and len({p.name for p in selected})==len(selected),"Invalid selected APK inventory")
    rows, provenance={},[]
    for p in selected:
        need(p.is_file() and not p.is_symlink(),"Invalid selected APK")
        digest=sha(p)
        need(digest in available,"Selected APK not from original APK set")
        with zipfile.ZipFile(p) as z:
            rows[p.name]=inventory(z)
            need(z.testzip() is None,"Selected APK CRC mismatch")
        provenance.append({"name":p.name,"archive_path":available[digest],"sha256":digest,"bytes":p.stat().st_size})
    result=compare(original,rows,RELEASE_NATIVE)
    need(result['asset_count']==1328 and result['native_count']==2,'Unexpected composed package payload count')
    return {"scope":"local_bundletool_device_split_payload_only",
            "package":RELEASE_ID,"bundle_sha256":BUNDLE_SHA,"apks_sha256":sha(apks),
            "selection":provenance,**result,"runtime_certified":False,"production_approved":False,
            "limits":["No device installation; manifest/signature/zipalign checked separately by CI.",
                      "No equivalence claim for Play-generated or Play-signed split sets.",
                      "Only selected asset and native byte identity, not complete resource table semantics."]}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("bundle","apks","selection","out"):
        p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    try:
        need(not a.out.exists(),"Report must be new")
        r=inspect(a.bundle,a.apks,a.selection)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(r,f,indent=2);f.write("\n")
        print("PASS selected game assets and ARM64 libraries match signed AAB")
    except (OSError,ValueError,zipfile.BadZipFile) as e:
        p.exit(1,"Split payload audit failed: "+str(e)+"\n")

if __name__=="__main__":main()
