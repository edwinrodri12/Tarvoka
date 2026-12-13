"""Review actual opaque physical meshes across all M03 LOD/damage states.

Compact topology is diagnostic, because a merged draw batch can contain
multiple touching shells. Cross-mesh candidates are not visual defects.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from collections import defaultdict
from diagnose_m03_nonbox_coplanar import audit_geometry,need
from diagnose_m03_triangle_topology import topology
from diagnose_m03_service_contact import classify

LABELS={"D0":(0,0),"D1":(1,0),"D2":(2,0),"D3":(3,0),"D4-start":(4,0),"D4-mid":(4,.5),"D4-end":(4,1),"D0-restored":(0,0)}
MODES={(6,False),(8,False),(13,False),(13,True)}
METRICS=("triangles","valid_faces","degenerate","collapsed_by_grid","boundary_edges","nonmanifold_edges","inconsistent_winding_edges","duplicate_same_facing_pairs","duplicate_opposite_facing_pairs")
SCOPE="M03 V{} physical opaque ship coordinates, FX excluded, ordinary and compact; three LODs and natural damage states"
def authored_revision(source):
    rows=re.findall(r'root\.set_meta\("m03_art_revision","([0-9]+\.[0-9]+)"\)',source)
    need(len(rows)==1,"one canonical M03 revision")
    return rows[0]

EFFECT_PREFIXES=("Dano/Fuego/","Dano/Humo/","Impacto/","TorreProa/DestelloProa/")
DAMAGE_EFFECTS={"Dano/Fuego/","Dano/Humo/"}

def valid_path(path):
    return isinstance(path,str) and all(p not in ("",".","..") for p in path.split("/")) and not any(ch in path for ch in ("\\","\x00"))

def effect_kind(path):
    return next((prefix for prefix in EFFECT_PREFIXES if path.startswith(prefix)),None)

def count(value):
    return type(value) is int and value>=0

def audit(path,revision="1.39"):
    need(isinstance(revision,str) and re.fullmatch(r"[0-9]+\.[0-9]+",revision) is not None,"expected authored revision")
    doc=json.loads(path.read_text())
    need(type(doc["schema"]) is int and doc["schema"]==1 and doc["scope"]==SCOPE.format(revision),"matrix scope")
    rows=doc["rows"]
    seen={}
    for r in rows:
        need(type(r["compact"]) is bool and type(r["faction"]) is int and r["faction"] in range(-1,8) and type(r["lod"]) is int and (r["lod"],r["compact"]) in MODES and r["revision"]==revision,"model identity")
        label=r["label"]
        need(label in LABELS and type(r["stage"]) is int and type(r["phase"]) in (int,float) and (r["stage"],r["phase"])==LABELS[label],"damage stage/phase")
        need(all(count(r[n]) for n in ("triangles","physical_meshes","visible")),"invalid state receipt counts")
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
        need(all(count(data[n]) for n in ("included","visible","triangles")) and data["included"]==len(data["parts"]) and data["visible"]==data["included"]+len(data["excluded"]),"visible coverage")
        paths=[r["path"] for r in data["parts"]+data["excluded"]]
        need(all(valid_path(p) for p in paths) and len(set(paths))==len(paths),"mesh paths")
        need(all(e["reason"]=="animated effect" and effect_kind(e["path"]) is not None for e in data["excluded"]),"physical exclusion")
        need(all(effect_kind(p["path"]) is None and isinstance(p["type"],str) and bool(p["type"]) and type(p["box"]) is bool for p in data["parts"]),"physical mesh identity")
        if data["included"]:
            need({"Casco","Superestructura"}<={p["path"] for p in data["parts"]},"missing core physical mesh")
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
        effects={effect_kind(e["path"]) for e in d["excluded"]}
        need(effects==(DAMAGE_EFFECTS if r["stage"] in (2,3) else set()),"actual stage effect coverage")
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

def allowed_pairs(compact):
    return {(("AcabadoNavalV16/LoteEstatico_2" if compact else f"AcabadoNavalV16/TapaServicio_{side}"),
             f"AcabadoSuperestructuraV110/MarcoServicioPopa_{side}") for side in (-1,1)}

def validate_candidates(mode,candidates):
    lod,compact=mode
    if lod!=13:
        need(not candidates,"new coplanar contact in tactical LOD")
        return
    keys=[(r["left"],r["right"]) for r in candidates]
    need(len(keys)==len(set(keys)) and set(keys)<=allowed_pairs(compact),"new physical coplanar contact")
    for r in candidates:
        need(0<r["intersection_area_sum"]<=.002677 and 0<r["max_triangle_area"]<=.001754 and type(r["triangle_pairs"]) is int and 1<=r["triangle_pairs"]<=8,"known contact area or triangle count grew")

def validate_topology(totals):
    need(all(type(totals[n]) is int and totals[n]==0 for n in METRICS[2:]),"new physical topology defect")

def guard(path,report,revision):
    source=json.loads(path.read_text())
    modes=defaultdict(set)
    for row in source["rows"]:
        modes[row["geometry_sha256"]].add((row["lod"],row["compact"]))
    for row in report["summary"]:
        need(row["unique_geometry"]==1,"faction geometry diverged")
    accepted=[]
    for key,g in report["groups"].items():
        validate_topology(g["topology"])
        candidates=g["cross_mesh"]["candidate_pairs"]
        for mode in modes[key]:
            validate_candidates(mode,candidates)
        if not candidates:continue
        need(len(modes[key])==1,"ambiguous known contact mode")
        mode=next(iter(modes[key]))
        classified=classify(json.loads(source["groups"][key]),g["cross_mesh"],allowed_pairs(mode[1]))
        need(len(classified)==len(candidates),"complete known contact classification")
        for c in classified:
            need(c["classification"]=="strictly interior in three sampled opaque closed cabin sections" and c["min_lateral_margin"]>.05 and c["min_longitudinal_margin"]>.004,"known contact is no longer safely interior in sampled sections")
        accepted.append(dict(geometry_sha256=key,lod=mode[0],compact=mode[1],contacts=classified))
    return dict(revision=revision,states=report["states"],models=report["models"],restorations=report["restorations"],geometry_groups=len(report["groups"]),known_interior_contact_groups=accepted,
                scope="zero per-mesh topology diagnostics; no new positive-area cross-mesh contact; sampled containment for known internal service contacts")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("inventory",type=Path,nargs="?");p.add_argument("--out",type=Path);p.add_argument("--art",type=Path);p.add_argument("--print-revision",action="store_true");p.add_argument("--guard",action="store_true");a=p.parse_args()
    revision=authored_revision(a.art.read_text()) if a.art else "1.39"
    if a.print_revision:
        need(a.art is not None and a.inventory is None,"revision source required")
        print(revision)
        raise SystemExit(0)
    need(a.inventory is not None and a.out is not None,"inventory and output required")
    report=audit(a.inventory,revision)
    if a.guard:
        report["guard"]=guard(a.inventory,report,revision)
        print("PASS M03 physical matrix strict guard:",json.dumps({k:v for k,v in report["guard"].items() if k!="known_interior_contact_groups"}|{"known_interior_contact_groups":len(report["guard"]["known_interior_contact_groups"])},sort_keys=True))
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
