"""Review actual opaque physical meshes across all M03 LOD/damage states.

Compact topology is diagnostic, because a merged draw batch can contain
multiple touching shells. Cross-mesh candidates are not visual defects.
"""
import argparse
import hashlib
import json
from pathlib import Path
from collections import defaultdict
from diagnose_m03_nonbox_coplanar import audit_geometry,need
from diagnose_m03_triangle_topology import topology

LABELS={"D0":(0,0),"D1":(1,0),"D2":(2,0),"D3":(3,0),"D4-start":(4,0),"D4-mid":(4,.5),"D4-end":(4,1),"D0-restored":(0,0)}
MODES={(6,False),(8,False),(13,False),(13,True)}
METRICS=("triangles","valid_faces","degenerate","collapsed_by_grid","boundary_edges","nonmanifold_edges","inconsistent_winding_edges","duplicate_same_facing_pairs","duplicate_opposite_facing_pairs")
SCOPE="M03 V1.39 physical opaque ship coordinates, FX excluded, ordinary and compact; three LODs and natural damage states"
def audit(path):
    doc=json.loads(path.read_text())
    need(doc["schema"]==1 and doc["scope"]==SCOPE,"matrix scope")
    rows=doc["rows"]
    seen={}
    for r in rows:
        need(type(r["compact"]) is bool and type(r["faction"]) is int and r["faction"] in range(-1,8) and (r["lod"],r["compact"]) in MODES and r["revision"]=="1.39","model identity")
        label=r["label"]
        need(label in LABELS and (r["stage"],r["phase"])==LABELS[label],"damage stage/phase")
        key=r["faction"],r["lod"],r["compact"],label
        need(key not in seen,"duplicate state")
        seen[key]=r
    need(set(seen)=={(f,l,c,s) for f in range(-1,8) for l,c in MODES for s in LABELS},"exact 288 state matrix")
    groups=doc["groups"]
    need(set(groups)=={r["geometry_sha256"] for r in rows},"geometry group inventory")
    results={}
    for key,payload in groups.items():
        need(hashlib.sha256(payload.encode()).hexdigest()==key,"exact geometry SHA")
        data=json.loads(payload)
        need(data["included"]==len(data["parts"]) and data["visible"]==data["included"]+len(data["excluded"]),"visible coverage")
        need(all(e["reason"]=="animated effect" for e in data["excluded"]),"physical exclusion")
        paths=[r["path"] for r in data["parts"]+data["excluded"]]
        need(len(set(paths))==len(paths),"mesh paths")
        findings=[]
        totals=dict.fromkeys(METRICS,0)
        for part in data["parts"]:
            t=topology(part["vertices"])
            for n in METRICS:totals[n]+=t[n]
            if any(t[n] for n in METRICS[2:]):
                findings.append(dict(path=part["path"],mesh_type=part["type"],**{n:t[n] for n in METRICS}))
        need(totals["triangles"]==data["triangles"],"triangle accounting")
        # All pairs, including boxes, in this matrix. The previous D0
        # inspection used a separate oriented-box audit.
        pair=audit_geometry(data,include_box_pairs=True)
        need(pair["box_box_excluded"]==0 and pair["eligible_mesh_pairs"]==data["included"]*(data["included"]-1)//2,"all mesh pairs")
        results[key]=dict(physical_meshes=data["included"],visible=data["visible"],excluded=data["excluded"],topology=totals,findings=findings,cross_mesh=pair)
    for r in rows:
        d=results[r["geometry_sha256"]]
        need(r["triangles"]==d["topology"]["triangles"] and r["physical_meshes"]==d["physical_meshes"] and r["visible"]==d["visible"],"state receipt counts")
        if r["label"]=="D4-end":
            need(r["triangles"]==r["physical_meshes"]==r["visible"]==0,"fully sunk physical mesh omission")
        else:need(r["triangles"]>0 and r["physical_meshes"]>0,"nonempty physical model")
    summary=[]
    for l,c in sorted(MODES):
        for label in LABELS:
            variants=[seen[f,l,c,label] for f in range(-1,8)]
            keys={r["geometry_sha256"] for r in variants}
            summary.append(dict(lod=l,compact=c,label=label,unique_geometry=len(keys),triangles=sorted({r["triangles"] for r in variants}),meshes=sorted({r["physical_meshes"] for r in variants}),groups=sorted(keys)))
        for f in range(-1,8):
            need(seen[f,l,c,"D0"]["geometry_sha256"]==seen[f,l,c,"D0-restored"]["geometry_sha256"],"exact restoration")
            need(seen[f,l,c,"D4-start"]["geometry_sha256"]==seen[f,l,c,"D4-mid"]["geometry_sha256"],"exact ship-local sinking geometry")
    for f in range(-1,8):
        for label in LABELS:
            need(seen[f,13,False,label]["triangles"]==seen[f,13,True,label]["triangles"],"compaction physical triangle parity")
    return dict(schema=1,inventory_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),states=len(rows),models=36,restorations=36,summary=summary,groups=results,
                scope="topology and all cross-mesh candidate pairs; FX excluded, compact contact seams diagnostic")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("inventory",type=Path);p.add_argument("--out",required=True,type=Path);a=p.parse_args()
    report=audit(a.inventory)
    a.out.write_text(json.dumps(report,sort_keys=True,indent=2)+"\n")
    for row in report["summary"]:
        keys=row["groups"]
        totals=[report["groups"][k]["topology"] for k in keys]
        print("M03_MATRIX",json.dumps({k:v for k,v in row.items() if k!="groups"}|{"topology_max":{m:max(t[m] for t in totals) for m in METRICS[2:]},"cross_mesh_candidates":max(len(report["groups"][k]["cross_mesh"]["candidate_pairs"]) for k in keys)},sort_keys=True))
    for k,g in report["groups"].items():
        if g["findings"]:
            print("M03_TOPOLOGY_FINDINGS",k,json.dumps(g["findings"][:10],sort_keys=True))
        if g["cross_mesh"]["candidate_pairs"]:
            print("M03_CONTACT_FINDINGS",k,json.dumps(g["cross_mesh"]["candidate_pairs"][:10],sort_keys=True))
    print("PASS M03 actual physical matrix: 288 states, 36 exact restorations and all mesh pair diagnostics")
