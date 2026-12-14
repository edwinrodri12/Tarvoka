#!/usr/bin/env python3
"""Prepare an isolated, non-debug API36 AAB experiment.
Requires a pinned successful native-release receipt and exact bytes. No
production ID, credentials, signing, store upload, or runtime certification.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile
import zipfile

from prepare_android_api36_lab import (
    NATIVE, LAB_ID, checked_entries, config, wrapper, preset, replace_aar, replace_once, need, sha,
)

RELEASE_ID = "com.edwinrodri12.tarvoka.api36releaseqa"
RELEASE_HEAD = "45e4134851dabee1576043562e40a959bcb04172"
NAMES = set(NATIVE)
CI_RECEIPT = "tools/api36_release_inputs.json"


def pinned_release(native_dir, receipt_path, receipt_sha, commit_path):
    need(re.fullmatch(r"[0-9a-f]{64}", receipt_sha) is not None, "Require exact receipt SHA256")
    need(not receipt_path.is_symlink() and not commit_path.is_symlink(), "Unsafe receipt path")
    raw = receipt_path.read_bytes()
    need(sha(raw) == receipt_sha, "Release native receipt SHA256 mismatch")
    need(commit_path.read_text().strip() == RELEASE_HEAD, "Unexpected release build commit")
    receipt = json.loads(raw)
    need(receipt.get("scope") == "experimental_release_native_static_only" and
         receipt.get("target") == "template_release" and receipt.get("native_alignment_pass") is True and
         receipt.get("debug_required_jni") == 37 and receipt.get("runtime_certified") is False and
         receipt.get("production_approved") is False and receipt.get("apk_exported") is False,
         "Native release receipt did not pass the expected static contract")
    debug, release = receipt.get("debug", {}), receipt.get("release", {})
    need(set(debug) == set(release) == NAMES, "Unexpected release library inventory")
    need({p.name for p in native_dir.iterdir()} == NAMES, "Unexpected release directory inventory")
    pins = {}
    for name in sorted(NAMES):
        path = native_dir / name
        need(path.is_file() and not path.is_symlink(), "Unsafe native input")
        row = release[name]
        need(debug[name]["sha256"] == NATIVE[name], "Wrong debug reference")
        need(row["file"] == name and row["soname"] == name and
             row["bytes"] == path.stat().st_size and 0 < row["bytes"] <= 128*1024*1024,
             "Wrong native identity")
        need(row["sha256"] == sha(path.read_bytes()), "Native input SHA256 mismatch")
        need(row["segments"] and all(x.get("page_aligned") is True and x.get("alignment",0) >= 16384
                                     for x in row["segments"]), "Native alignment receipt mismatch")
        pins[name] = row["sha256"]
    engine = "libgodot_android.so"
    cpp = "libc++_shared.so"
    need(pins[engine] != NATIVE[engine] and pins[cpp] == NATIVE[cpp],
         "Debug engine reused or libc++ changed")
    jni = set(debug[engine]["jni"])
    need(len(jni) == 37 and jni <= set(release[engine]["jni"]), "JNI continuity mismatch")
    return pins


def release_preset(text):
    # Reuse the already validated debug conversion, changing only the
    # experiment package and output name. Never use the real app ID here.
    patched = preset(text)
    patched = replace_once(patched, r'^package/unique_name="'+re.escape(LAB_ID)+r'"$',
                           'package/unique_name="'+RELEASE_ID+'"')
    patched = replace_once(patched, r'^package/name="TARVOKA API36 LAB"$',
                           'package/name="TARVOKA API36 RELEASE QA"')
    patched = replace_once(patched, r'^export_path="build/TARVOKA-api36-lab.aab"$',
                           'export_path="build/TARVOKA-api36-release-qa.aab"')
    # The receipt is an input to CI, not a Godot resource. Preserve the
    # existing export exclusions, adding only this exact tracked path.
    filters = re.findall(r'^exclude_filter="([^"]*)"$', patched, re.M)
    need(len(filters) == 1, "Expected exactly one release exclusion filter")
    existing = [p.strip() for p in filters[0].split(",") if p.strip()]
    need(len(existing) == len(set(existing)) and CI_RECEIPT not in existing,
         "Unexpected existing CI receipt exclusion")
    patched = replace_once(patched, r'^exclude_filter="[^"]*"$',
                           'exclude_filter="' + ",".join(existing+[CI_RECEIPT]) + '"')
    need('package/signed=false' in patched and not re.search(r'^keystore/',patched,re.M),
         "Unexpected signing setup")
    return patched


def prepare(project, template, native_dir, receipt, receipt_sha, commit_path):
    project = project.resolve()
    android = project/"android"
    p = project/"export_presets.cfg"
    need(p.is_file() and not p.is_symlink() and not android.exists() and not android.is_symlink(),
         "Expected disposable checkout without Android template")
    pins = pinned_release(native_dir, receipt, receipt_sha, commit_path)
    original = p.read_bytes()
    patched = release_preset(original.decode("utf-8"))
    native = {n:(native_dir/n).read_bytes() for n in NAMES}
    # Finish validating and patching in a temporary sibling directory before
    # creating android/ in the checkout. Refuse an existing project.
    with tempfile.TemporaryDirectory(prefix=".api36-release-",dir=project) as tmp:
        staged = Path(tmp)/"android"
        build = staged/"build"
        build.mkdir(parents=True)
        with zipfile.ZipFile(template) as z:
            entries = checked_entries(z)
            normalized = [x.filename.rstrip("/") for x in entries]
            need(len(set(normalized)) == len(normalized), "Ambiguous template paths")
            for i in entries:
                if i.is_dir():
                    continue
                target=build/i.filename
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(z.read(i))
        for name, fn in (("config.gradle",config),("gradle/wrapper/gradle-wrapper.properties",wrapper)):
            target=build/name
            target.write_text(fn(target.read_text()))
        (build/"gradlew").chmod(0o755)
        (build/".gdignore").write_text("")
        (staged/".build_version").write_text("4.3.stable\n")
        aar=build/"libs/release/godot-lib.template_release.aar"
        debug=build/"libs/debug/godot-lib.template_debug.aar"
        need(aar.is_file() and debug.is_file(),"Missing separate release and debug AARs")
        debug_hash=sha(debug.read_bytes())
        report=replace_aar(aar,native)
        need(sha(debug.read_bytes())==debug_hash,"Debug AAR changed")
        need(not android.exists() and p.read_bytes()==original,"Checkout changed during preparation")
        staged.rename(android)
        try:
            p.write_text(patched)
        except OSError:
            shutil.rmtree(android)
            p.write_bytes(original)
            raise
    return {"scope":"nondebug_api36_release_template_lab_only","package":RELEASE_ID,
            "target":"template_release","export_flag":"--export-release","min_sdk":21,"target_sdk":36,
            "native_release_commit":RELEASE_HEAD,"native_receipt_sha256":receipt_sha,
            "native_sha256":pins,"aar":report,"debug_aar_unchanged":True,
            "signing":"none_until_explicit_disposable_lab_signature","production_approved":False,
            "runtime_certified":False}


def main():
    a=argparse.ArgumentParser(description=__doc__)
    for key in ("project","template","native-dir","receipt","commit-path","out"):
        a.add_argument("--"+key,type=Path,required=True)
    a.add_argument("--receipt-sha",required=True)
    args=a.parse_args()
    try:
        need(not args.out.exists() and not args.out.is_symlink(),"Output must be new")
        result=prepare(args.project,args.template,args.native_dir,args.receipt,args.receipt_sha,args.commit_path)
        with args.out.open("x",encoding="utf-8") as f:
            json.dump(result,f,indent=2)
            f.write("\n")
        print("PASS disposable non-debug API36 release template preparation; no release claim")
    except (OSError,ValueError,KeyError,TypeError,zipfile.BadZipFile) as e:
        a.exit(1,"Release lab preparation blocked: "+str(e)+"\n")


if __name__=="__main__":
    main()
