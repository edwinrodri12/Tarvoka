"""Prepare exact intersection polygons from the certified geometry archive."""
import argparse
import hashlib
import json
from pathlib import Path
from diagnose_m03_nonbox_coplanar import triangle, need
from diagnose_m03_service_contact import faces, intersection_polygon

def prepare(inventory,diagnosis,out):
    source=json.loads(inventory.read_text())
    d=json.loads(diagnosis.read_text())
    need(len(source["groups"])==1 and set(source["groups"])==set(d["groups"]),"exact single geometry group")
    key,payload=next(iter(source["groups"].items()))
    need(hashlib.sha256(payload.encode()).hexdigest()==key,"geometry SHA")
    parts={r["path"]:r for r in json.loads(payload)["parts"]}
    pairs=d["groups"][key]["candidate_pairs"]
    need(len(pairs)==2,"two exact contact pairs")
    rows=[]
    for pair in pairs:
        a,b=pair["left"],pair["right"]
        polys=[]
        for ta in faces(parts[a]):
            for tb in faces(parts[b]):
                poly=intersection_polygon(ta,tb)
                if poly:polys.append(poly)
        need(len(polys)==pair["triangle_pairs"],"exact overlap polygons")
        vertices=[]
        for poly in polys:
            for i in range(1,len(poly)-1):
                t=[poly[0],poly[i],poly[i+1]]
                if triangle(t) is not None:
                    vertices.extend(t)
        need(vertices,"actual diagnostic marker faces")
        rows.append(dict(left=a,right=b,triangles=vertices))
    out.write_text(json.dumps(dict(inventory_sha256=hashlib.sha256(inventory.read_bytes()).hexdigest(),markers=rows),sort_keys=True)+"\n")

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("inventory",type=Path)
    p.add_argument("diagnosis",type=Path)
    p.add_argument("out",type=Path)
    a=p.parse_args();prepare(a.inventory,a.diagnosis,a.out)
