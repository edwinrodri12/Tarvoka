"""Diagnose same-facing positive-area coplanar triangles across actual M03 meshes.

Box/box pairs remain covered by the independent permanent oriented-box guard.
This reports candidates, not visible defects; no raster or hardware claim.
"""
import argparse
import hashlib
import itertools
import json
import math
from pathlib import Path
import unittest

PLANE_EPS=1e-6
NORMAL_EPS=1e-6
AREA_EPS=1e-8

def need(ok,why):
    if not ok:
        raise ValueError(why)

def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def length(a): return math.sqrt(dot(a,a))
def unit(a):
    n=length(a)
    return tuple(x/n for x in a)
def bounds(points):
    return (tuple(min(p[i] for p in points) for i in range(3)),tuple(max(p[i] for p in points) for i in range(3)))
def overlaps(a,b):
    return all(a[0][i]<=b[1][i]+PLANE_EPS and b[0][i]<=a[1][i]+PLANE_EPS for i in range(3))
def triangle(points):
    a,b,c=points
    n=cross(sub(b,a),sub(c,a))
    if length(n)<=2*AREA_EPS:
        return None
    return (tuple(points),unit(n),bounds(points))

def cross2(a,b): return a[0]*b[1]-a[1]*b[0]
def signed_area(poly): return sum(cross2(a,b) for a,b in zip(poly,poly[1:]+poly[:1]))*.5
def clip(subject,cutter):
    result=list(subject)
    orientation=1 if signed_area(cutter)>0 else -1
    for a,b in zip(cutter,cutter[1:]+cutter[:1]):
        if not result:
            break
        edge=sub(b,a)
        old=result
        result=[]
        previous=old[-1]
        pd=cross2(edge,sub(previous,a))*orientation
        for current in old:
            cd=cross2(edge,sub(current,a))*orientation
            if (pd>=0)!=(cd>=0):
                denom=pd-cd
                if abs(denom)>1e-12:
                    t=max(0,min(1,pd/denom))
                    result.append(tuple(x+(y-x)*t for x,y in zip(previous,current)))
            if cd>=0:
                result.append(current)
            previous,pd=current,cd
    return result

def face_overlap(a,b):
    ap,n,ab=a
    bp,m,bb=b
    if not overlaps(ab,bb) or dot(n,m)<=0 or length(cross(n,m))>NORMAL_EPS:
        return 0.
    origin=ap[0]
    if any(abs(dot(n,sub(p,origin)))>PLANE_EPS for p in bp):
        return 0.
    if any(abs(dot(m,sub(p,bp[0])))>PLANE_EPS for p in ap):
        return 0.
    u=unit(sub(ap[1],origin))
    v=unit(cross(n,u))
    def project(points):
        return [(dot(u,sub(p,origin)),dot(v,sub(p,origin))) for p in points]
    poly=clip(project(ap),project(bp))
    area=abs(signed_area(poly)) if len(poly)>=3 else 0.
    return area if area>AREA_EPS else 0.

def audit_geometry(data,include_box_pairs=False):
    rows=data["parts"]
    need(data["visible"]==data["included"]+len(data["excluded"]) and data["included"]==len(rows),"coverage inventory")
    paths=[r["path"] for r in rows]+[r["path"] for r in data["excluded"]]
    need(len(paths)==len(set(paths)),"duplicate mesh paths")
    entries=[]
    triangles=degenerate=0
    for row in rows:
        vertices=row["vertices"]
        need(type(row["box"]) is bool and vertices and len(vertices)%3==0 and all(len(v)==3 and all(type(x) in (int,float) and math.isfinite(x) for x in v) for v in vertices),"triangle input")
        triangles+=len(vertices)//3
        faces=[]
        for i in range(0,len(vertices),3):
            t=triangle(vertices[i:i+3])
            if t is None: degenerate+=1
            else: faces.append(t)
        entries.append((row["path"],row["box"],bounds(vertices),faces))
    need(triangles==data["triangles"],"exact triangle inventory")
    count=box_excluded=broad=0
    hits=[]
    for left,right in itertools.combinations(entries,2):
        if left[1] and right[1] and not include_box_pairs:
            box_excluded+=1
            continue
        count+=1
        if not overlaps(left[2],right[2]):
            continue
        broad+=1
        # First clip the triangle bounding boxes against the entire other
        # mesh bounds, then test actual faces, not AABB area.
        aa=[t for t in left[3] if overlaps(t[2],right[2])]
        bb=[t for t in right[3] if overlaps(t[2],left[2])]
        areas=[]
        for a in aa:
            for b in bb:
                area=face_overlap(a,b)
                if area>0:
                    areas.append(area)
        if areas:
            hits.append(dict(left=left[0],right=right[0],triangle_pairs=len(areas),intersection_area_sum=math.fsum(areas),max_triangle_area=max(areas)))
    need(count+box_excluded==len(entries)*(len(entries)-1)//2,"mesh pair coverage")
    return dict(visible_meshes=data["visible"],opaque_meshes=len(entries),box_meshes=sum(x[1] for x in entries),
                nonbox_meshes=sum(not x[1] for x in entries),excluded=data["excluded"],triangles=triangles,
                degenerate_triangles=degenerate,eligible_mesh_pairs=count,box_box_excluded=box_excluded,
                broad_phase_pairs=broad,candidate_pairs=sorted(hits,key=lambda x:(-x["intersection_area_sum"],x["left"],x["right"])))

def audit(path):
    doc=json.loads(path.read_text())
    need(doc["schema"]==1 and doc["scope"]=="LOD13 D0 visible Buque, actual opaque triangle geometry, no effects or compact batching","scope")
    variants=doc["variants"]
    need(len(variants)==9 and {x["faction"] for x in variants}==set(range(-1,8)) and all(x["revision"]=="1.39" for x in variants),"variant identity")
    groups=doc["groups"]
    need(set(groups)=={x["geometry_sha256"] for x in variants},"geometry groups")
    results={}
    for key,payload in groups.items():
        need(hashlib.sha256(payload.encode()).hexdigest()==key,"actual geometry SHA256")
        result=audit_geometry(json.loads(payload))
        need(result["box_meshes"]>=212 and result["nonbox_meshes"]>0 and result["triangles"]>0,"preserve broad geometry coverage")
        results[key]=result
    return dict(schema=1,scope="cross-mesh same-facing positive-area coplanar triangle candidates; at least one non-box, no claim of visible defects",
                plane_epsilon=PLANE_EPS,normal_epsilon=NORMAL_EPS,area_epsilon=AREA_EPS,
                variants=variants,groups=results)

class GeometryContract(unittest.TestCase):
    def setUp(self):
        self.a=triangle([(0,0,0),(2,0,0),(0,2,0)])
    def test_positive(self):
        b=triangle([(1,0,0),(3,0,0),(1,2,0)])
        self.assertAlmostEqual(face_overlap(self.a,b),.5,places=8)
        self.assertAlmostEqual(face_overlap(b,self.a),.5,places=8)
    def test_identical(self): self.assertAlmostEqual(face_overlap(self.a,self.a),2.)
    def test_edge(self): self.assertEqual(face_overlap(self.a,triangle([(2,0,0),(4,0,0),(2,2,0)])),0.)
    def test_opposite(self): self.assertEqual(face_overlap(self.a,triangle([(0,0,0),(0,2,0),(2,0,0)])),0.)
    def test_separation(self): self.assertEqual(face_overlap(self.a,triangle([(0,0,.0002),(2,0,.0002),(0,2,.0002)])),0.)
    def test_tilt(self): self.assertEqual(face_overlap(self.a,triangle([(0,0,0),(2,0,.01),(0,2,0)])),0.)
    def test_degenerate(self): self.assertIsNone(triangle([(0,0,0),(1,0,0),(2,0,0)]))
    def test_rotated(self):
        a=self.a[0]
        b=[(1,0,0),(3,0,0),(1,2,0)]
        def rotate(p):
            x,y,z=p
            return (x+1,y*.6-z*.8-2,y*.8+z*.6+3)
        self.assertAlmostEqual(face_overlap(triangle(list(map(rotate,a))),triangle(list(map(rotate,b)))),.5,places=8)
    def test_cross_mesh_scope(self):
        vertices=list(self.a[0])
        data=dict(visible=3,included=3,excluded=[],triangles=3,parts=[dict(path="a",box=True,vertices=vertices),dict(path="b",box=True,vertices=vertices),dict(path="c",box=False,vertices=vertices)])
        result=audit_geometry(data)
        self.assertEqual(result["box_box_excluded"],1)
        self.assertEqual(result["eligible_mesh_pairs"],2)
        self.assertEqual(len(result["candidate_pairs"]),2)
        all_pairs=audit_geometry(data,include_box_pairs=True)
        self.assertEqual(all_pairs["box_box_excluded"],0)
        self.assertEqual(len(all_pairs["candidate_pairs"]),3)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inventory",type=Path,nargs="?")
    p.add_argument("--out",type=Path)
    p.add_argument("--self-test",action="store_true")
    a=p.parse_args()
    if a.self_test:
        result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(GeometryContract))
        if not result.wasSuccessful(): raise SystemExit(1)
    if a.inventory:
        result=audit(a.inventory)
        need(a.out is not None,"output required")
        a.out.write_text(json.dumps(result,sort_keys=True,indent=2)+"\n")
        print("PASS M03 nonbox diagnostic:",json.dumps({k:{n:v[n] for n in ("visible_meshes","opaque_meshes","box_meshes","nonbox_meshes","triangles","degenerate_triangles","eligible_mesh_pairs","broad_phase_pairs")} | {"candidate_pairs":len(v["candidate_pairs"])} for k,v in result["groups"].items()},sort_keys=True))
