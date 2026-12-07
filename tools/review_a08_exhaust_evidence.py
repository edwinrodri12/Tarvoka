"""Independent fourth-mode audit layered over the certified three-mode auditor."""
import argparse
import json
import re
from pathlib import Path
from urllib.parse import parse_qs, urlparse
from PIL import Image
from review_a08_evidence import ALIASES, ACTIONS, browser, model_identity, need, read_json, rgb, sha, unique

FIELD="a08_exhaust_source_sha256"
CAP="a08_exhaust_review"

def source_identity(model,finish,exhaust,adapter):
    identity=model_identity(model,finish)
    need(b'res://scripts/ui/A08ExhaustInspectionReview.gd' in Path(model).read_bytes(),"Missing model dependency")
    source=Path(exhaust).read_bytes()
    need(b'const FLAG:String="a08_exhaust_conformal_review"' in source and b'const TRIANGLE_BUDGET:int=248' in source and b'func apply(' in source,"Wrong exhaust source contract")
    studio=Path(adapter).read_bytes()
    need(b'revision-motores' in studio and b'_a08_exhaust_requested' in studio and b'A08ExhaustReview.FLAG' in studio,"Wrong exhaust adapter contract")
    need(identity.get("cockpit_review")=="conformal-v1","Missing cockpit predecessor")
    return dict(identity,exhaust_sha256=sha(exhaust),adapter_sha256=sha(adapter))

def audit(root,source,identity,pck,public=False):
    result=browser(root,source,identity["model_sha256"],public=public,expected_finish=identity["finish_sha256"],expected_optional="structural-v1",expected_cockpit="conformal-v1")
    standard=read_json(unique(root,"report.json"))
    third=read_json(unique(root,"cockpit-review.json"))
    fourth=read_json(unique(root,"exhaust-review.json"))
    manifest=standard["manifest"]
    need(re.fullmatch("[a-f0-9]{64}",identity["exhaust_sha256"]) is not None,"Invalid independent exhaust digest")
    need(manifest.get(FIELD)==identity["exhaust_sha256"] and manifest.get(CAP)=="conformal-v1","Wrong exhaust manifest identity")
    need(manifest.get("bundle_sha256")==sha(pck),"Wrong archived PCK digest")
    need(standard["served"]==manifest,"Standard full manifest differs")
    for field in ("manifest","served","base"):
        need(fourth.get(field)==standard[field],"Fourth receipt differs: "+field)
    rows=fourth["reports"]
    need(len(rows)==2 and {row["alias"] for row in rows}==set(ALIASES),"Wrong fourth alias inventory")
    prior={row["alias"]:row for row in third["reports"]}
    hashes={}
    for row in rows:
        alias=row["alias"]
        dims=ALIASES[alias]
        old=prior[alias]["info"]
        new=row["info"]
        need((row["width"],row["height"])==dims and row["errors"]==[],"Wrong fourth viewport or browser errors")
        url=urlparse(row["url"]); base=urlparse(standard["base"])
        need((url.scheme,url.netloc,url.path)==(base.scheme,base.netloc,base.path) and not url.fragment and parse_qs(url.query)=={"unidad":[alias],"rev":[source],"arte":["revision-motores"]},"Wrong fourth route")
        for field in ("role","revision","same_selector","lod","stage","factions","damage_states","transparent","actions"):
            need(new[field]==old[field],"Fourth changed "+field)
        need(new["review"]=="exhaust" and new["review_active"] is True and new["review_extra_triangles"]==1164 and (new["visible_meshes"],new["triangles"])==(110,4820) and 0<new["width_ratio"]<=.84 and 0<new["height_ratio"]<=.80,"Wrong fourth topology or framing")
        need(ACTIONS<=set(new["actions"]),"Missing native actions")
        p=unique(root,f"a08-exhaust-{alias}.png")
        image=rgb(p,dims)
        with Image.open(p) as raw:
            need(raw.convert("RGBA").getchannel("A").getextrema()==(255,255),"Nonopaque fourth framebuffer")
        need(len(image.resize((160,90)).quantize(colors=64).getcolors() or [])>=16,"Flat fourth frame")
        hashes[alias]=sha(p)
    need(len(set(hashes.values()))==2,"Duplicate fourth frames")
    result["exhaust"]={"hashes":hashes,"module_sha256":identity["exhaust_sha256"],"adapter_sha256":identity["adapter_sha256"],"bundle_sha256":sha(pck),"review":"conformal-v1"}
    return result

def main():
    p=argparse.ArgumentParser()
    for key in ("archive","model","finish","exhaust","adapter","pck","out"):
        p.add_argument("--"+key,type=Path,required=True)
    p.add_argument("--source",required=True)
    p.add_argument("--public",action="store_true")
    a=p.parse_args()
    result=audit(a.archive,a.source,source_identity(a.model,a.finish,a.exhaust,a.adapter),a.pck,a.public)
    a.out.parent.mkdir(parents=True,exist_ok=True)
    a.out.write_text(json.dumps(result,indent=2,allow_nan=False))
    print("PASS INDEPENDENT A08 FOUR MODE ARCHIVE",result["exhaust"])

if __name__=="__main__":
    main()
