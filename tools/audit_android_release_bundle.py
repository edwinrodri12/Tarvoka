#!/usr/bin/env python3
"""Static non-debug AAB/universal APK contract; separate from runtime and signing.
Reuse exact native/payload verifier, require non-debug manifest and compare
Godot asset inventory against the already audited debug build.
"""
import argparse
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET
import zipfile

from audit_api36_bundle_payload import audit, inventory
from prepare_android_api36_lab import need, NATIVE
from prepare_android_api36_release_lab import pinned_release, RELEASE_ID, RELEASE_HEAD, CI_RECEIPT

ANDROID="{http://schemas.android.com/apk/res/android}"
STUDIO_EXCLUSIONS = frozenset("installTime/assets/scripts/ui/"+name+suffix
    for name in ("M03StudioControlsV1","M03StudioFrameV1","M07StudioControlsV1","M07StudioFrameV16","G13InspectionStudio","AttackHelicopterNightStudioV144")
    for suffix in (".gdc",".gd.remap"))
RETAINED_TERRAIN = frozenset("installTime/assets/scripts/ui/"+name+suffix
    for name in ("TerrainStudioRoadShore3D","TerrainStudioSnowPaletteV15")
    for suffix in (".gdc",".gd.remap"))


def manifest_contract(bundle_manifest, apk_badging, bundle_config):
    root=ET.fromstring(bundle_manifest)
    need(root.tag=="manifest" and root.get("package")==RELEASE_ID,"Wrong isolated release package")
    sdk=root.findall("uses-sdk"); app=root.findall("application")
    need(len(sdk)==len(app)==1,"Ambiguous manifest application or SDK")
    need(sdk[0].get(ANDROID+"minSdkVersion")=="21" and sdk[0].get(ANDROID+"targetSdkVersion")=="36",
         "Wrong bundle SDK")
    need(app[0].get(ANDROID+"debuggable","false")=="false" and
         app[0].get(ANDROID+"testOnly","false")=="false","Debuggable or test-only bundle")
    need(app[0].get(ANDROID+"extractNativeLibs")=="true","Unexpected native packaging policy")
    rows=apk_badging.splitlines()
    package=[x for x in rows if x.startswith("package: name=")]
    need(len(package)==1 and package[0].startswith("package: name='"+RELEASE_ID+"' "),"Wrong universal package")
    need(rows.count("targetSdkVersion:'36'")==1 and rows.count("sdkVersion:'21'")==1,"Wrong universal SDK")
    need(not any(x.startswith(("application-debuggable","application-testOnly","application-test-only")) for x in rows),
         "Debuggable or test-only universal APK")
    abis=[x for x in rows if x.startswith("native-code:")]
    need(abis==["native-code: 'arm64-v8a'"],"Wrong universal ABI")
    alignment=bundle_config["optimizations"]["uncompressNativeLibraries"]["alignment"]
    need(alignment=="PAGE_ALIGNMENT_16K","Wrong bundle alignment policy")
    return {"package":RELEASE_ID,"target_sdk":36,"min_sdk":21,"debuggable":False,"test_only":False,
            "abi":"arm64-v8a","alignment_policy":alignment,"extract_native_libs":True}


def asset_parity(release_bundle, debug_bundle, expected_debug_sha, *, studio_clean=False):
    from audit_android_native_symbols import sha
    need(re.fullmatch(r"[0-9a-f]{64}",expected_debug_sha) and sha(debug_bundle)==expected_debug_sha,
         "Wrong debug reference bundle")
    with zipfile.ZipFile(debug_bundle) as z:
        old=inventory(z)
    with zipfile.ZipFile(release_bundle) as z:
        new=inventory(z)
    prefix="installTime/assets/"
    a={k:v for k,v in old.items() if k.startswith(prefix)}
    b={k:v for k,v in new.items() if k.startswith(prefix)}
    need(prefix+CI_RECEIPT not in a and prefix+CI_RECEIPT not in b,"CI input receipt leaked into game assets")
    removed=set(a)-set(b)
    added=set(b)-set(a)
    expected=STUDIO_EXCLUSIONS if studio_clean else frozenset()
    need(a and b and removed==expected and not added,"Release asset inventory differs from debug reference: "+repr({"removed":sorted(removed),"added":sorted(added)}))
    if studio_clean:
        need(RETAINED_TERRAIN<=set(b),"Runtime terrain helpers missing")
    # Release GDScript bytecode and imported resource metadata can differ.
    # Report those differences, but don't presume byte equality of all assets.
    changed=sorted(k for k in b if a[k]!=b[k])
    audio=[k for k in a if "/audio/" in k and k.endswith(".wav")]
    need(all(a[k]==b[k] for k in audio),"Release audio PCM changed")
    return {"same_inventory":not removed,"entries":len(b),"identical_bytes":len(b)-len(changed),
            "reference_entries":len(a),"removed_paths":sorted(removed),"added_paths":sorted(added),
            "studio_clean":studio_clean,
            "changed_paths":changed,"debug_reference_sha256":expected_debug_sha}


PROFILE_PREFIX = "BUNDLE-METADATA/com.android.tools.build.profiles/"
PROFILE_NAMES = ("baseline.prof", "baseline.profm")


def universal_asset_parity(unsigned, apk):
    """Allow only exact bundletool baseline profile relocations.

    The surrounding audit independently verifies that signed AAB bytes
    equal unsigned payload bytes and verifies both native libraries.
    """
    with zipfile.ZipFile(unsigned) as z:
        original=inventory(z)
    with zipfile.ZipFile(apk) as z:
        final=inventory(z)
    install={n.removeprefix("installTime/"):v for n,v in original.items() if n.startswith("installTime/assets/")}
    base={n.removeprefix("base/"):v for n,v in original.items() if n.startswith("base/assets/")}
    actual={n:v for n,v in final.items() if n.startswith("assets/")}
    need(bool(install) and not (set(install)&set(base)),"Missing or ambiguous install-time/base assets")
    meta={n:v for n,v in original.items() if n.startswith(PROFILE_PREFIX)}
    expected_meta={PROFILE_PREFIX+n for n in PROFILE_NAMES}
    need(not meta or set(meta)==expected_meta,"Unexpected or incomplete baseline profile metadata")
    profiles={"assets/dexopt/"+n:meta[PROFILE_PREFIX+n] for n in PROFILE_NAMES if meta}
    game={**base,**install}
    need(not (set(game)&set(profiles)),"Baseline profile destination collides with game assets")
    expected={**game,**profiles}
    missing=sorted(set(expected)-set(actual))
    extra=sorted(set(actual)-set(expected))
    changed=sorted(n for n in set(expected)&set(actual) if expected[n]!=actual[n])
    need(not (missing or extra or changed),"Universal asset inventory or bytes differ from bundle: "+
         repr({"missing":missing[:10],"extra":extra[:10],"changed":changed[:10]}))
    return {"universal_assets_verified":len(actual),"game_and_base_assets_verified":len(game),
            "baseline_profile_relocations":[{"source":PROFILE_PREFIX+n,"destination":"assets/dexopt/"+n,
              "sha256":profiles["assets/dexopt/"+n]} for n in PROFILE_NAMES if meta],
            "ci_receipt_present":"assets/"+CI_RECEIPT in game}


def inspect(unsigned,signed,apk,debug_bundle,debug_sha,pins,bundle_manifest,apk_badging,bundle_config,*,studio_clean=False):
    need(set(pins)==set(NATIVE) and pins["libgodot_android.so"]!=NATIVE["libgodot_android.so"] and
         pins["libc++_shared.so"]==NATIVE["libc++_shared.so"],"Wrong release native pins")
    payload=audit(unsigned,signed,apk,pins)
    universal=universal_asset_parity(unsigned,apk)
    need(not universal["ci_receipt_present"],"CI input receipt leaked into game assets")
    return {"scope":"nondebug_api36_bundle_static_contract_only",
            "native_release_commit":RELEASE_HEAD,"manifest":manifest_contract(bundle_manifest,apk_badging,bundle_config),
            "payload":payload,"debug_asset_parity":asset_parity(unsigned,debug_bundle,debug_sha,studio_clean=studio_clean),
            **universal,"runtime_certified":False,"production_approved":False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("unsigned","signed","apk","debug-bundle","native-dir","receipt","commit-path",
                 "bundle-manifest","apk-badging","bundle-config","out"):
        p.add_argument("--"+name,type=Path,required=True)
    p.add_argument("--receipt-sha",required=True);p.add_argument("--debug-sha",required=True)
    p.add_argument("--studio-clean",action="store_true",help="Require exactly the 12 approved authoring-only exclusions")
    a=p.parse_args()
    try:
        need(not a.out.exists() and not a.out.is_symlink(),"Output must be new")
        pins=pinned_release(a.native_dir,a.receipt,a.receipt_sha,a.commit_path)
        report=inspect(a.unsigned,a.signed,a.apk,a.debug_bundle,a.debug_sha,pins,
                       a.bundle_manifest.read_text(),a.apk_badging.read_text(),json.loads(a.bundle_config.read_text()),studio_clean=a.studio_clean)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(report,f,indent=2);f.write("\n")
        print("PASS non-debug API36 manifest, native payload and universal assets; no production claim")
    except (ValueError,OSError,TypeError,KeyError,ET.ParseError,zipfile.BadZipFile) as e:
        p.exit(1,"Release bundle audit blocked: "+str(e)+"\n")


if __name__=="__main__":
    main()
