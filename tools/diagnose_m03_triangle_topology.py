"""Topology triage for actual M03 triangle inventory; not a watertightness claim.

Positions are welded within deterministic rounded grid bins for diagnosis only.
Open surfaces, intentional separate panels and material seams are not failures.
No mesh geometry is edited. No new Godot export is required.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
import math
from pathlib import Path
from diagnose_m03_nonbox_coplanar import triangle, need

GRID=1e-6
MAX_EXAMPLES=12

def weld(p):
    need(len(p)==3 and all(type(x) in (int,float) and math.isfinite(x) for x in p),"finite vertex")
    return tuple(round(x/GRID) for x in p)

def topology(vertices):
    need(len(vertices)>0 and len(vertices)%3==0,"triangle inventory")
    ids={}
    points=[]
    def index(p):
        key=weld(p)
        if key not in ids:
            ids[key]=len(points)
            points.append(key)
        return ids[key]
    edges=defaultdict(list)
    faces=defaultdict(list)
    neighbors=defaultdict(set)
    active=set()
    degenerate=collapsed=0
    for i in range(0,len(vertices),3):
        raw=vertices[i:i+3]
        if triangle(raw) is None:
            degenerate+=1
            continue
        v=tuple(index(p) for p in raw)
        if len(set(v))!=3:
            collapsed+=1
            continue
        f=i//3
        active.add(f)
        key=tuple(sorted(v))
        parity=sum(v[a]>v[b] for a in range(3) for b in range(a+1,3))%2
        faces[key].append((f,parity))
        for a,b in zip(v,v[1:]+v[:1]):
            edges[min(a,b),max(a,b)].append((f,1 if a<b else -1))
    boundary=[]
    nonmanifold=[]
    inconsistent=[]
    for e,incidents in edges.items():
        for f,_ in incidents:
            neighbors[f].update(g for g,_ in incidents if g!=f)
        if len(incidents)==1:
            boundary.append(e)
        elif len(incidents)>2:
            nonmanifold.append(e)
        elif incidents[0][1]==incidents[1][1]:
            inconsistent.append(e)
    duplicate_same=duplicate_opposite=0
    for group in faces.values():
        counts=Counter(parity for _,parity in group)
        duplicate_same+=sum(n*(n-1)//2 for n in counts.values())
        duplicate_opposite+=counts[0]*counts[1]
    remaining=set(active)
    components=[]
    while remaining:
        todo=[remaining.pop()]
        size=0
        while todo:
            face=todo.pop()
            size+=1
            other=remaining.intersection(neighbors[face])
            remaining.difference_update(other)
            todo.extend(other)
        components.append(size)
    def examples(rows):
        return [[list(points[i]) for i in edge] for edge in rows[:MAX_EXAMPLES]]
    need(sum(components)==len(active),"face component accounting")
    need(len(active)+degenerate+collapsed==len(vertices)//3,"triangle accounting")
    return dict(triangles=len(vertices)//3,valid_faces=len(active),degenerate=degenerate,
                collapsed_by_grid=collapsed,welded_vertices=len(points),edges=len(edges),
                boundary_edges=len(boundary),nonmanifold_edges=len(nonmanifold),
                inconsistent_winding_edges=len(inconsistent),
                duplicate_same_facing_pairs=duplicate_same,duplicate_opposite_facing_pairs=duplicate_opposite,
                face_components=sorted(components,reverse=True),
                boundary_examples_grid=examples(boundary),nonmanifold_examples_grid=examples(nonmanifold),
                winding_examples_grid=examples(inconsistent))

def audit(path):
    doc=json.loads(path.read_text())
    need(doc["schema"]==1 and doc["scope"]=="LOD13 D0 visible Buque, actual opaque triangle geometry, no effects or compact batching","source scope")
    variants=doc["variants"]
    need(len(variants)==9 and {r["faction"] for r in variants}==set(range(-1,8)) and all(r["revision"]=="1.39" for r in variants),"variant identity")
    groups=doc["groups"]
    need(set(groups)=={r["geometry_sha256"] for r in variants},"geometry group inventory")
    results={}
    for sha,payload in groups.items():
        need(hashlib.sha256(payload.encode()).hexdigest()==sha,"geometry hash")
        d=json.loads(payload)
        need(d["visible"]==d["included"]+len(d["excluded"]) and len(d["parts"])==d["included"],"mesh coverage")
        paths=[r["path"] for r in d["parts"]+d["excluded"]]
        need(len(paths)==len(set(paths)),"duplicate path")
        rows=[]
        for part in d["parts"]:
            need(type(part["box"]) is bool,"mesh type")
            rows.append(dict(path=part["path"],mesh_type=part["type"],box=part["box"],**topology(part["vertices"])))
        need(sum(r["triangles"] for r in rows)==d["triangles"],"actual triangle count")
        totals={k:sum(r[k] for r in rows) for k in ("triangles","valid_faces","degenerate","collapsed_by_grid","boundary_edges","nonmanifold_edges","inconsistent_winding_edges","duplicate_same_facing_pairs","duplicate_opposite_facing_pairs")}
        results[sha]=dict(meshes=len(rows),excluded=d["excluded"],totals=totals,parts=rows)
    return dict(schema=1,grid=GRID,scope="per-mesh topology triage, rounded position weld, open edges may be intentional, not proof of visible defects",
                inventory_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),variants=variants,groups=results)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inventory",type=Path)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    result=audit(a.inventory)
    a.out.write_text(json.dumps(result,sort_keys=True,indent=2)+"\n")
    print("PASS M03 topology inventory:",json.dumps({k:v["totals"] for k,v in result["groups"].items()},sort_keys=True))
