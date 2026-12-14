"""Exact safe-content versus successful visible-navigation APK comparison.
Reuses previously tested Godot 4.3 normalization; no new APK or runtime claim.
"""
import argparse
import hashlib
import io
import json
import re
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

from audit_api36_godot_export_equivalence import decoder,gdc,scene,uid_cache,uid_number
from audit_api36_back_payload_delta import normalized_import,normalized_sample
from prepare_android_api36_lab import need
from audit_android_dex_delta import parse as parse_dex

APK_NAME="TARVOKA-playable-emulator-qa.apk"
PINS={
    "visible":dict(archive="a6cead51c1bb781de4283c8681b20e98056203fae2e6cff17de03b222de20172",
                   build="1c5f42b58b55d85941d390d1d5b443a1d19f021f51799cd77b7a935ebcad2fe5",
                   apk="e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7",
                   head="a39d334f05751d4851506e8470b582a8e8795e47",
                   java="2affe68d0baed53d57361a34d2be7f5d69e23fbf82758cd7a69f78c32a137e91"),
    "safe":dict(archive="4d48e1726b64c7b96207e99faa917303649b9f7e35cf884f6d16a8308468447d",
                build="fda13e48ee7e6ca0437e9640413f19274ddfe609f4ad0306d7e328109b30bf42",
                apk="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3",
                head="f6a2745f1fee8a1300eb21067c293535a59fa144",
                java="336db0c153db27372a1be8e1a4f1d90e58bd56d8c63da59c332044ca51ab6a33")}
REFS={"battle-reference.json":"1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5",
      "pending-reference.json":"a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6"}
SOURCE="a8d7461cdb97a05816379b7deec23d73d5f0faec53179d22d3db3549161bf432"
EXTERNAL={"classes3.dex","META-INF/ANDROIDD.SF","META-INF/ANDROIDD.RSA","META-INF/MANIFEST.MF"}
CACHE="assets/.godot/uid_cache.bin"


def sha(b):return hashlib.sha256(b).hexdigest()


def zip_checked(raw,count):
    z=ZipFile(io.BytesIO(raw));names=z.namelist()
    need(len(names)==len(set(names))==count and z.testzip() is None,"ZIP inventory/CRC mismatch")
    need(all(not n.startswith("/") and ".." not in n.split("/") for n in names),"Unsafe path")
    return z


def open_pair(archive,build,role):
    p=PINS[role];raw=Path(archive).read_bytes();evidence=Path(build).read_bytes()
    need(sha(raw)==p["archive"] and sha(evidence)==p["build"],"Archive SHA mismatch")
    with zip_checked(raw,8) as z,zip_checked(evidence,21) as ev:
        need(z.read("source_commit.txt")==ev.read("source_commit.txt") and z.read("source_commit.txt").decode().strip()==p["head"],"Commit mismatch")
        apk=z.read(APK_NAME)
        need(sha(apk)==p["apk"],"APK hash mismatch")
        for item,path in ((z,APK_NAME),(ev,"build/"+APK_NAME)):
            need(item.read("apk.sha256").decode().split()==[p["apk"],path],"APK receipt mismatch")
        need(z.read("main-source.sha256")==ev.read("main-source.sha256") and sha(z.read("main-source.sha256"))==SOURCE,"Source manifest mismatch")
        for name,h in REFS.items():
            need(sha(z.read(name))==h and z.read(name.replace(".json",".sha256")).decode().split()==[h,name],"Reference mismatch")
        java=ev.read("api36-back-bridge.java")
        prep=json.loads(ev.read("api36-preparation.json"))
        need(sha(java)==p["java"]==prep["activity_patched_sha256"],"Java bridge receipt mismatch")
        need(prep["production_approved"] is False and prep["arm64_certified"] is False,"Wrong scope")
        fixed={n:sha(ev.read(n)) for n in ("api36-export-presets.cfg","api36-config.gradle","api36-manifest.txt","badging.txt")}
        return apk,java,prep,fixed


def normalized_resources(z,lib):
    result={};cache=uid_cache(z.read(CACHE));imports=set()
    for n in sorted(z.namelist()):
        if not n.startswith("assets/"):continue
        raw=z.read(n)
        if n.endswith(".gdc"):v=sha(gdc(raw,lib))
        elif n.endswith(".scn"):v=sha(scene(raw))
        elif n.endswith(".sample"):v=normalized_sample(raw)
        elif n.endswith(".import"):
            m=re.findall(rb'(?m)^uid="uid://([a-z0-9]+)"$',raw)
            path="res://"+n[len("assets/"):-7]
            need(len(m)==1 and cache.get(path)==uid_number(m[0].decode("ascii")),"Import UID/cache mismatch")
            imports.add(path);v=normalized_import(raw)
        elif n==CACHE:continue
        else:continue
        result[n]=v
    need(imports==set(cache),"UID cache roster mismatch")
    return result,cache



APP=b"Lcom/godot/game/GodotApp;"
RUNNER=b"Lcom/godot/game/GodotApp$2;"
LISTENER=b"Lcom/godot/game/GodotApp$3;"
CALLBACK=b"Lcom/godot/game/GodotApp$1;"
def method(owner,name,params=()):
    return (owner,name,(b"V",params))

ADDED_METHODS={method(LISTENER,b"<init>",(APP,)),method(LISTENER,b"onGlobalLayout"),
               method(APP,b"-$$Nest$mattachSafeContentLab",(APP,)),
               method(APP,b"-$$Nest$mupdateSafeContentLab",(APP,)),
               *(method(APP,n) for n in (b"attachSafeContentLab",b"detachSafeContentLab",b"onDestroy",b"updateSafeContentLab"))}
ADDED_FIELDS={(LISTENER,b"this$0",APP),(APP,b"labLastReceipt",b"Ljava/lang/String;"),
              (APP,b"labLayout",b"Landroid/view/ViewTreeObserver$OnGlobalLayoutListener;"),
              (APP,b"labRoot",b"Landroid/view/ViewGroup;"),
              *((APP,n,b"I") for n in (b"labLeft",b"labTop",b"labRight",b"labBottom"))}
CHANGED_CODE={method(APP,b"<init>"),method(RUNNER,b"run")}


def dex_delta(a,b):
    x,y=parse_dex(a),parse_dex(b)
    exact={"classes":{LISTENER},"field_defs":ADDED_FIELDS,"method_defs":ADDED_METHODS,"code":ADDED_METHODS}
    for k,allowed in exact.items():
        removed=set(x[k])-set(y[k]);added=set(y[k])-set(x[k])
        changed={n for n in set(x[k])&set(y[k]) if x[k][n]!=y[k][n]}
        need(not removed and added==allowed and changed==(CHANGED_CODE if k=="code" else set()),"Unexpected symbolic DEX declaration/code delta: "+k)
    for k in ("types","protos","fields","methods"):need(set(x[k])<=set(y[k]),"Removed DEX reference")
    removed=x["strings"]-y["strings"]
    need(len(removed)==1 and next(iter(removed)).startswith(b"~~~{"),"Unexpected removed DEX string")
    # Independently check the registration and committed callback bodies survive,
    # and the focus handler still calls the same posted runnable.
    unchanged=(method(APP,b"onCreate",(b"Landroid/os/Bundle;",)),
               method(CALLBACK,b"handleOnBackPressed"),
               method(APP,b"onWindowFocusChanged",(b"Z",)))
    need(all(x["code"][k]==y["code"][k] for k in unchanged),"Existing Back/visibility dispatch code changed")
    return dict(scope="symbolic DEX035 declarations, instructions and catches; not full semantic or verifier approval",
                existing_code_items=len(x["code"]),unchanged_existing_code_items=len(x["code"])-len(CHANGED_CODE),
                changed_existing_methods=sorted(k[0].decode()+"->"+k[1].decode() for k in CHANGED_CODE),
                added_methods=sorted(k[0].decode()+"->"+k[1].decode() for k in ADDED_METHODS),
                added_fields=len(ADDED_FIELDS),added_classes=1,back_registration_unchanged=True,
                committed_callback_unchanged=True,focus_override_unchanged=True,
                metadata_and_runtime_certified=False)


def inspect(visible,visible_build,safe,safe_build):
    a,ja,pa,fa=open_pair(visible,visible_build,"visible")
    b,jb,pb,fb=open_pair(safe,safe_build,"safe")
    # Known fixed build inputs must stay byte-identical; Java delta is separately pinned.
    need(all(fa[k]==fb[k] for k in ("api36-export-presets.cfg","api36-config.gradle","api36-manifest.txt")),"Unexpected build config delta")
    need(pa["native"]==pb["native"] and pb.get("safe_content_experiment")=="dynamic_window_insets_root_padding","Wrong native experiment")
    need(ja.count(b"GodotApp.super.onBackPressed();")==jb.count(b"GodotApp.super.onBackPressed();")==1,"Back bridge changed")
    lib=decoder()
    with zip_checked(a,1445) as x,zip_checked(b,1445) as y:
        need(set(x.namelist())==set(y.namelist()),"APK path delta")
        changes={n for n in x.namelist() if x.read(n)!=y.read(n)}
        need({n for n in changes if not n.startswith("assets/")}==EXTERNAL,"Unexpected nonasset delta")
        assets=changes-EXTERNAL
        groups=Counter(Path(n).suffix for n in assets)
        need(groups=={".gdc":506,".scn":52,".import":26,".sample":12,".bin":1} and CACHE in assets,"Unexpected asset delta")
        nx,cx=normalized_resources(x,lib);ny,cy=normalized_resources(y,lib)
        need(nx==ny and set(cx)==set(cy),"Normalized asset delta")
        need(assets-{CACHE}<=set(nx),"Unclassified asset")
        need(Counter(Path(n).suffix for n in nx)=={".gdc":588,".scn":52,".sample":12,".import":26},"Wrong resource inventory")
        need(all(cx[k]!=cy[k] for k in cx),"Unexpected reused UID")
        for n,h in pa["native"].items():need(sha(x.read(n))==sha(y.read(n))==h,"Native library mismatch")
        stable={n:sha(x.read(n)) for n in ("classes.dex","classes2.dex","AndroidManifest.xml","resources.arsc","assets/_cl_")}
        need(all(sha(y.read(n))==h for n,h in stable.items()),"Stable binary member changed")
        return dict(schema=1,scope="two exact x86 APKs and normalized Godot serialized resources only",pins=PINS,
                    apk_entries=1445,changed_entries=len(changes),byte_identical_entries=1445-len(changes),
                    regenerated_assets=len(assets),normalized_resource_count=len(nx),normalized_resource_hashes=nx,
                    uid_cache_entries=len(cx),changed_nonassets=sorted(EXTERNAL),stable_binary_hashes=stable,
                    classes3_dex={"visible":sha(x.read("classes3.dex")),"safe":sha(y.read("classes3.dex"))},
                    source_manifest_sha256=SOURCE,references=REFS,unclassified_asset_changes=0,
                    dex_symbolic_delta=dex_delta(x.read("classes3.dex"),y.read("classes3.dex")),
                    dex_semantics_certified=False,geometry_certified=False,gesture_regression_certified=False,
                    hardware_certified=False,production_approved=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("visible","visible-build","safe","safe-build","out"):p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    a.out.write_text(json.dumps(inspect(a.visible,a.visible_build,a.safe,a.safe_build),indent=2)+"\n")
    print("PASS exact safe-content payload, 678 normalized resources, 26 UID mappings, no unclassified asset changes")
