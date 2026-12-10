"""Budget-only proof for the exact V1.38 -> V1.39 housing revision pair.

Do not use this report as a physical-silhouette or global-raster pass.
"""
import argparse
import json
from pathlib import Path
from review_m03_material_delta import (open_proof,native_faction_inputs,
    verify_material_inventory,receipts,ART,TEST,RASTERS)
from review_m03_cross_proof import need,read_zip,sha,action_rgb

ART_IDENTITIES=("f5745e812a16bbd77609c3235b9654f60aa29e0b729d820452ec922069110e02",
                "1b17e575d3ef3f3f4fbaad1fafc68f68fbc7fbd0bf4e685d090a8471ebb30624")
COLOR_COUNTS={"inspection_aft.png":-30,"sink_half.png":-1,
              "view_0.png":122,"view_1.png":88,"view_2.png":-102}


def native_budget(before,after,old_work,new_work):
    need((before["revision"],after["revision"])==("1.38","1.39"),
         "unexpected revision pair")
    need((before["source_sha256"][ART],after["source_sha256"][ART])==ART_IDENTITIES,
         "unexpected art identity")
    need(before["budgets"]==after["budgets"],"native triangle budget changed")
    need(before["unique_resources"]==after["unique_resources"]==166 and
         before["instances"]==after["instances"]==3960,"native cache changed")
    need(len(old_work["states"])==135 and old_work["states"]==new_work["states"],
         "native workload changed")
    for proof,work in ((before,old_work),(after,new_work)):
        need(proof["revision"]==work["revision"] and
             work["unique_resources"]==proof["unique_resources"] and
             work["instances"]==proof["instances"],"inconsistent workload receipt")
    x,y=before["silhouettes"],after["silhouettes"]
    need(set(x)==set(y),"color silhouette inventory")
    differences={}
    for name in x:
        if x[name] is None or y[name] is None:
            need(x[name]==y[name] is None,"empty silhouette changed")
            continue
        need(x[name]["bounds"]==y[name]["bounds"],"color-derived bounds changed")
        delta=y[name]["foreground"]-x[name]["foreground"]
        if delta:
            differences[name]=delta
    need(differences==COLOR_COUNTS,"unexpected color-derived silhouette differences")
    return dict(states=135,resources=166,instances=3960,budgets=after["budgets"],
                color_count_deltas=differences,
                physical_silhouette_certified=False)


def compare_budget(a,b):
    need((a["revision"],b["revision"])==("1.38","1.39"),"unexpected revision pair")
    need((a["sources"][ART],b["sources"][ART])==ART_IDENTITIES,"unexpected art identity")
    need({k:v for k,v in a["sources"].items() if k not in (ART,TEST)}==
         {k:v for k,v in b["sources"].items() if k not in (ART,TEST)},
         "reference dependency identity changed")
    need(a["detail"]["Bastion_V25"]==b["detail"]["Bastion_V25"],"Bastion detail changed")
    verify_material_inventory(a["detail"][a["key"]],b["detail"][b["key"]],1,"detail inventory changed")
    for stage in ("D0","D3","repaired"):
        verify_material_inventory(a["compact"][stage],b["compact"][stage],1,"compact inventory changed")
        for model in ("Bastion_V25","M03"):
            ka=(a["key"] if model=="M03" else model)+"_"+stage
            kb=(b["key"] if model=="M03" else model)+"_"+stage
            verify_material_inventory(a["metrics"][ka],b["metrics"][kb],
                                      int(model=="M03"),"comparison inventory changed")
    refs=sorted(n for n in RASTERS if "bastion_" in n)
    need(len(refs)==12,"Bastion image inventory")
    for name in refs:
        need(action_rgb(a["archive"][name])==action_rgb(b["archive"][name]),
             "Bastion reference changed")
    return dict(reference_frames=len(refs),compact=b["compact"],
                detail=b["detail"][b["key"]],material_increment=1)


def audit(paths,hashes):
    a,b=(open_proof(paths[i],hashes[i],rev)
         for i,rev in enumerate(("1.38","1.39")))
    result=compare_budget(a,b)
    x,_=native_faction_inputs(paths[2],hashes[2],a,())
    y,_=native_faction_inputs(paths[3],hashes[3],b,())
    old_raw=read_zip(paths[2])["workload.json"]
    new_raw=read_zip(paths[3])["workload.json"]
    need(sha(old_raw)==x["workload_sha256"] and sha(new_raw)==y["workload_sha256"],
         "workload SHA mismatch")
    result["native"]=native_budget(x,y,json.loads(old_raw),json.loads(new_raw))
    result["archives"]=hashes
    result["scope"]="exact source-pair budget replay only; no global raster or physical silhouette certification"
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--archives",nargs=4,type=Path,required=True)
    p.add_argument("--hashes",nargs=4,required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    result=audit(a.archives,a.hashes)
    a.output.write_text(json.dumps(result,sort_keys=True,indent=2)+"\n")
    print("PASS M03 V1.39 budget only: exact 135 states, unchanged geometry and cache, one added local material, all 12 Bastion reference frames unchanged")

if __name__=="__main__":
    main()
