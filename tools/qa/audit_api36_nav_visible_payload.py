#!/usr/bin/env python3
"""Compare exact historical and navigation-visible x86 APK packages.

Read-only host evidence. Resource serialization changes are not silently
normalized or declared semantically equivalent. No runtime/ARM64 approval.
"""
import argparse
import hashlib
import io
import json
import re
import stat
import subprocess
import sys
import zipfile
from pathlib import Path, PurePosixPath

OLD="de497a6266027be60e29aaee766c40cb16189fda"
NEW="a39d334f05751d4851506e8470b582a8e8795e47"
APK="TARVOKA-playable-emulator-qa.apk"
PINS={
    "old":(16717616937,"bb9a37733197ce8b7a228c13d66d9bfc7aac3227fa76beab80dbe2ea2a02f0bf"),
    "new":(16786394066,"a6cead51c1bb781de4283c8681b20e98056203fae2e6cff17de03b222de20172"),
    "evidence":(16785829769,"1c5f42b58b55d85941d390d1d5b443a1d19f021f51799cd77b7a935ebcad2fe5"),
}
OLD_APK_SHA="d8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de"
NATIVE={"lib/x86_64/libgodot_android.so","lib/x86_64/libc++_shared.so"}
DELTA={".github/workflows/api36-game-nav-visible.yml",
       "tools/prepare_android_api36_x86.py","tools/test_api36_legacy_back.py",
       "tools/qa/android_pending_back_action.py","tools/qa/android_pending_order_trial.py",
       "tools/qa/audit_android_pending_order.py","tools/qa/test_android_pending_back_action.py",
       "tools/qa/android_nav_visible_guard.py"}


def require(ok,message):
    if not ok: raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def safe_name(name):
    p=PurePosixPath(name)
    require(name and not name.startswith("/") and "\\" not in name and
            not re.match(r"^[A-Za-z]:",name) and
            all(k not in ("",".","..") for k in name.rstrip("/").split("/")) and
            p.as_posix()==name.rstrip("/"),"Unsafe ZIP path")
    return p.as_posix()


def inventory(raw, keep=False):
    files={}
    seen=set()
    total=0
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        for entry in z.infolist():
            name=safe_name(entry.filename)
            require(name not in seen,"Duplicate ZIP entry")
            seen.add(name)
            require(not stat.S_ISLNK(entry.external_attr>>16) and not entry.flag_bits&1,
                    "Unsupported ZIP member")
            total+=entry.file_size
            require(entry.file_size<=128*1024*1024 and total<=512*1024*1024,
                    "Archive expansion bound")
            if not entry.is_dir():
                data=z.read(entry) # exact CRC validation
                files[name]=data if keep else sha(data)
    require(files,"Empty ZIP")
    return files


def outer(path,role):
    require(path.stat().st_size<=160*1024*1024,"Outer archive too large")
    raw=path.read_bytes()
    require(sha(raw)==PINS[role][1],"Wrong pinned archive: "+role)
    return inventory(raw,keep=True)


def decode(data):
    return data.decode("utf-8").strip()


def verify_member(container,name):
    raw=container[name]
    require(decode(container[name.removesuffix(".json")+".sha256"]).split()==[sha(raw),name],
            "Reference digest mismatch")
    return raw


def verify_build(container,commit):
    require(decode(container["source_commit.txt"])==commit,"Build source mismatch")
    raw=container[APK]
    require(decode(container["apk.sha256"]).split()==[sha(raw),APK],"APK digest mismatch")
    require(verify_member(container,"pending-reference.json") and
            verify_member(container,"battle-reference.json"),"Missing game references")
    return raw


def group(path):
    if path.startswith("assets/"): return "game_assets"
    if path.startswith("lib/"): return "native"
    if re.fullmatch(r"classes(?:[0-9]+)?\.dex",path): return "dex"
    if path=="AndroidManifest.xml": return "manifest"
    if re.fullmatch(r"META-INF/[^/]+\.(?:SF|RSA|DSA|EC|MF)",path,re.I): return "signing"
    return "other"


def compare(old,new):
    delta={}
    counts={}
    for name in sorted(set(old)|set(new)):
        category=group(name)
        c=counts.setdefault(category,{"identical":0,"changed":0,"added":0,"removed":0})
        a,b=old.get(name),new.get(name)
        status="identical" if a==b else "added" if a is None else "removed" if b is None else "changed"
        c[status]+=1
        if status!="identical":
            delta[name]={"group":category,"status":status,"old":a,"new":b}
    require({n for n in old if n.startswith("lib/") and n.endswith(".so")}==
            {n for n in new if n.startswith("lib/") and n.endswith(".so")}==NATIVE,
            "Native ABI inventory changed")
    require(all(old[n]==new[n] for n in NATIVE),"Native library bytes changed")
    return counts,delta


def verify_source(checkout,old,new,reported):
    actual=set(subprocess.check_output(["git","diff","--name-only",OLD,NEW],
                                       cwd=checkout,text=True).splitlines())
    require(actual==DELTA==set(decode(reported).splitlines()),"Unexpected source-tree delta")
    # Verify each archived trigger manifest on its original immutable checkout.
    for source,build in ((OLD,old),(NEW,new)):
        for line in decode(build["main-source.sha256"]).splitlines():
            m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
            require(m is not None,"Malformed source manifest")
            value,path=m.groups()
            safe_name(path)
            raw=subprocess.check_output(["git","show",source+":"+path],cwd=checkout)
            require(sha(raw)==value,"Source manifest hash mismatch: "+path)
    return {"changed_paths":sorted(actual),"original_declared_sources":len(decode(old["main-source.sha256"]).splitlines()),
            "new_declared_sources":len(decode(new["main-source.sha256"]).splitlines()),
            "declared_manifest_byte_identical":old["main-source.sha256"]==new["main-source.sha256"]}


def audit(old,new,evidence,checkout,out):
    a,b=verify_build(old,OLD),verify_build(new,NEW)
    require(sha(a)==OLD_APK_SHA,"Historical APK SHA mismatch")
    for path in ("pending-reference.json","pending-reference.sha256",
                 "battle-reference.json","battle-reference.sha256"):
        require(old[path]==new[path],"Game reference bytes changed: "+path)
    require(decode(evidence["source_commit.txt"])==NEW and
            decode(evidence["nav-original-commit.txt"])==OLD,"Build evidence identity mismatch")
    require(evidence["main-source.sha256"]==new["main-source.sha256"],"Build source receipt mismatch")
    require(decode(evidence["apk.sha256"]).split()==[sha(b),"build/"+APK],"Build APK receipt mismatch")
    source=verify_source(checkout,old,new,evidence["nav-source-delta.txt"])
    old_inv,new_inv=inventory(a),inventory(b)
    counts,delta=compare(old_inv,new_inv)
    with zipfile.ZipFile(io.BytesIO(b)) as z:
        require(set(z.namelist())==set(decode(evidence["entries.txt"]).splitlines()),"Archived APK inventory mismatch")
    prep=json.loads(evidence["api36-preparation.json"])
    require(prep["navigation_visibility_experiment"]=="api36_status_hidden_navigation_visible" and
            prep["activity_back_dispatcher_bridge"] is True and prep["target_sdk"]==36 and
            prep["arm64_certified"] is False and prep["production_approved"] is False,
            "Invalid experimental preparation receipt")
    require(prep["native"]=={n:new_inv[n] for n in NATIVE},"Native preparation receipt mismatch")
    bridge=evidence["api36-back-bridge.java"]
    require(sha(bridge)==prep["activity_patched_sha256"] and
            bridge.count(b'GodotApp.super.onBackPressed();')==1 and
            bridge.count(b'controller.show(android.view.WindowInsets.Type.navigationBars());')==1,
            "Unexpected Java preparation receipt")
    require(decode(evidence["api36-export-presets.cfg"]).splitlines().count("screen/immersive_mode=false")==1,
            "Missing exact immersive preset")
    for n in ("assets/project.binary","assets/scenes/Main.tscn.remap"):
        require(n in old_inv and n in new_inv,"Missing playable resource: "+n)
    out.mkdir(parents=True,exist_ok=True)
    (out/"old.apk").write_bytes(a)
    (out/"new.apk").write_bytes(b)
    report={"status":"PASS","scope":"exact pinned x86 APK byte comparison only",
            "archive_pins":{k:{"id":v[0],"sha256":v[1]} for k,v in PINS.items()},
            "source":source,"references_byte_identical":True,
            "old_apk_sha256":sha(a),"new_apk_sha256":sha(b),"native_sha256":prep["native"],
            "java_sha256":sha(bridge),"old_files":len(old_inv),"new_files":len(new_inv),
            "counts":counts,"changed_members":delta,
            "asset_byte_identical":not any(x["group"]=="game_assets" for x in delta.values()),
            "native_byte_identical":True,"manifest_byte_identical":old_inv.get("AndroidManifest.xml")==new_inv.get("AndroidManifest.xml"),
            "project_binary_identical":old_inv["assets/project.binary"]==new_inv["assets/project.binary"],
            "compiled_game_scripts_changed":sorted(n for n,x in delta.items() if x["group"]=="game_assets" and n.endswith(".gdc")),
            "resource_semantic_equivalence_certified":False,"runtime_certified":False,
            "physical_arm64_certified":False,"production_approved":False}
    (out/"payload-delta.json").write_text(json.dumps(report,indent=2)+"\n")
    summary={k:v for k,v in report.items() if k!="changed_members"}
    print(json.dumps(summary,indent=2))
    return report


def self_test():
    import unittest
    class Tests(unittest.TestCase):
        def test_delta(self):
            a={n:"native" for n in NATIVE}
            a.update({"assets/a":"x","classes.dex":"a","META-INF/CERT.RSA":"x","AndroidManifest.xml":"m"})
            b=dict(a,**{"assets/a":"y","classes.dex":"b","assets/new":"z"})
            c,d=compare(a,b)
            self.assertEqual(c["game_assets"],{"identical":0,"changed":1,"added":1,"removed":0})
            self.assertEqual(d["classes.dex"]["group"],"dex")
            self.assertEqual(c["signing"]["identical"],1)
            self.assertEqual(c["native"]["identical"],2)
            for bad in (dict(b,**{next(iter(NATIVE)):"changed"}),dict(b,**{"lib/arm64-v8a/libother.so":"x"})):
                with self.assertRaises(ValueError): compare(a,bad)
        def test_paths(self):
            self.assertEqual(safe_name("assets/foo"),"assets/foo")
            for name in ("../a","/a","a//b","a\\b","C:/a"):
                with self.assertRaises(ValueError): safe_name(name)
        def test_zip(self):
            b=io.BytesIO()
            with zipfile.ZipFile(b,"w") as z:z.writestr("x",b"data")
            self.assertEqual(inventory(b.getvalue()),{"x":sha(b"data")})
            b=io.BytesIO()
            with zipfile.ZipFile(b,"w") as z:z.writestr("../x",b"bad")
            with self.assertRaises(ValueError): inventory(b.getvalue())
        def test_groups(self):
            self.assertEqual(group("assets/classes.dex"),"game_assets")
            self.assertEqual(group("META-INF/com.android.tools.build.libraries"),"other")
            self.assertEqual(group("META-INF/CERT.RSA"),"signing")
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests))
    require(result.wasSuccessful(),"Payload comparator fixture failure")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("old","new","evidence","out"):p.add_argument("--"+n,type=Path)
    p.add_argument("--checkout",type=Path,default=Path("."))
    p.add_argument("--self-test",action="store_true")
    a=p.parse_args()
    if a.self_test:self_test()
    if all((a.old,a.new,a.evidence,a.out)):
        audit(outer(a.old,"old"),outer(a.new,"new"),outer(a.evidence,"evidence"),a.checkout,a.out)
    elif not a.self_test:p.error("all three archives and output required")


if __name__=="__main__":
    main()
