"""Strict archived APK comparison: only the intended HomeMenu script may differ.
Exact candidate pair, not a proof of runtime or general semantic equivalence.
"""
import argparse
import json
from collections import Counter
from pathlib import Path
from audit_api36_safe_content_payload import (
    sha,zip_checked,normalized_resources,decoder,need,APK_NAME,CACHE,
)

PINS={
 "old":("e8f080990e6caeffc29e697d27ae1a862914c0a382f0ea6db49b841e01abc2d0",
        "bf30d36574e26690d60daa6a564a1a397e4b51d6adb115bed8abe021e8de3f62",27,
        "dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1",
        "276513c049cc69fc052e287a032145b5cfaacff4",
        "7a6ac92f08cd5c79433cc89abea26ba63905924124f1f4e27319e38c15758bc1"),
 "new":("6a761c620fba7fe41aa50af38d9cee2ffd6b29380d509c54a0bdc44107ce3a2e",
        "ea02ee4e4026791b003b0002f86276c3b71b4c0050d377dcb5848629d75a4fa9",28,
        "dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76",
        "d1424add7fed7a0fb797458dbc6b39fd85157a3f",
        "ba02d1c4e3bbb6f872923dfd8e1a7488f840dec1a409589824c9343a90ad3852")}
REFS={"battle-reference.json":"1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5",
      "pending-reference.json":"bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2"}
SIGNATURE={"META-INF/ANDROIDD.SF","META-INF/ANDROIDD.RSA","META-INF/MANIFEST.MF"}
HOME="assets/scripts/ui/HomeMenu.gdc"


def load(archive,build,role):
    ah,bh,count,apk_hash,head,manifest=PINS[role]
    raw=Path(archive).read_bytes();evidence=Path(build).read_bytes()
    need(sha(raw)==ah and sha(evidence)==bh,"Archive SHA mismatch")
    with zip_checked(raw,8) as z,zip_checked(evidence,count) as ev:
        need(z.read("source_commit.txt")==ev.read("source_commit.txt") and z.read("source_commit.txt").decode().strip()==head,"Source mismatch")
        apk=z.read(APK_NAME);need(sha(apk)==apk_hash,"APK mismatch")
        for a,path in ((z,APK_NAME),(ev,"build/"+APK_NAME)):
            need(a.read("apk.sha256").decode().split()==[apk_hash,path],"APK receipt mismatch")
        m=z.read("main-source.sha256")
        need(m==ev.read("main-source.sha256") and sha(m)==manifest,"Manifest mismatch")
        pairs=[line.split(maxsplit=1) for line in m.decode().splitlines()]
        sources={path:h for h,path in pairs}
        need(len(pairs)==len(sources)==103,"Source manifest inventory mismatch")
        for n,h in REFS.items():
            need(sha(z.read(n))==h and z.read(n.replace(".json",".sha256")).decode().split()==[h,n],"Reference mismatch")
        fixed={n:sha(ev.read(n)) for n in ("api36-back-bridge.java","api36-config.gradle","api36-export-presets.cfg","api36-manifest.txt")}
        return apk,sources,fixed


def audit(old,old_build,new,new_build):
    a,sa,fa=load(old,old_build,"old");b,sb,fb=load(new,new_build,"new")
    need(set(sa)==set(sb) and {k for k in sa if sa[k]!=sb[k]}=={"scripts/ui/HomeMenu.gd","tools/qa/android_pending_order_trial.py"},"Unexpected source delta")
    need(fa==fb,"Native configuration delta")
    lib=decoder()
    with zip_checked(a,1447) as x,zip_checked(b,1447) as y:
        need(set(x.namelist())==set(y.namelist()),"APK path delta")
        changed={n for n in x.namelist() if x.read(n)!=y.read(n)}
        need({n for n in changed if not n.startswith("assets/")}==SIGNATURE,"Unexpected nonasset delta")
        assets=changed-SIGNATURE
        need(Counter(Path(n).suffix for n in assets)=={".gdc":513,".scn":52,".import":26,".sample":12,".bin":1} and CACHE in assets,"Unexpected asset delta")
        nx,cx=normalized_resources(x,lib);ny,cy=normalized_resources(y,lib)
        need(set(nx)==set(ny) and set(cx)==set(cy),"Normalized inventory mismatch")
        need(Counter(Path(n).suffix for n in nx)=={".gdc":589,".scn":52,".sample":12,".import":26},"Unexpected resource inventory")
        need({n for n in nx if nx[n]!=ny[n]}=={HOME},"Unexpected normalized code/resource delta")
        need(assets-{CACHE}<=set(nx),"Unclassified resource")
        need(all(cx[k]!=cy[k] for k in cx),"Unexpected retained UID")
        stable={n:sha(x.read(n)) for n in x.namelist() if not n.startswith("assets/") and n not in SIGNATURE}
        need(all(sha(y.read(n))==h for n,h in stable.items()),"Nonasset bytes changed")
        return dict(scope="exact unified home APK serialized payload delta",apk_entries=1447,
                    changed_entries=len(changed),byte_identical_entries=1447-len(changed),
                    normalized_resources=len(nx),normalized_identical=len(nx)-1,
                    gdc_total=589,gdc_normalized_identical=588,scene_count=52,sample_count=12,
                    import_count=26,uid_cache_entries=len(cx),intended_code_change=HOME,
                    home_normalized_sha256={"old":nx[HOME],"new":ny[HOME]},
                    normalized_old=nx,normalized_new=ny,source_changes={k:[sa[k],sb[k]] for k in sa if sa[k]!=sb[k]},
                    stable_nonasset_hashes=stable,reference_hashes=REFS,unclassified_asset_changes=0,
                    runtime_certified=False,hardware_certified=False,production_approved=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("old","old-build","new","new-build","out"):p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    a.out.write_text(json.dumps(audit(a.old,a.old_build,a.new,a.new_build),indent=2)+"\n")
    print("PASS exact unified APK: only HomeMenu GDC changed after strict normalization")
