"""Classify the two real service contact polygons against opaque cabin sections.

Three actual simple shell sections with strictly positive edge clearance
provide sampled geometric containment, not a blanket visual or material claim.
No raster/production edit. All intersections come from the archived triangles.
"""
import argparse
import json
import math
from pathlib import Path
from collections import defaultdict
from diagnose_m03_nonbox_coplanar import (triangle, face_overlap, clip, signed_area,
    sub, dot, cross, unit, length, PLANE_EPS, AREA_EPS, need)
from diagnose_m03_triangle_topology import topology

def faces(row):
    v=row["vertices"]
    return [t for i in range(0,len(v),3) if (t:=triangle(v[i:i+3])) is not None]

def intersection_polygon(a,b):
    if face_overlap(a,b)<=0:
        return []
    ap,n,_=a
    bp,_,_=b
    origin=ap[0]
    u=unit(sub(ap[1],origin))
    v=unit(cross(n,u))
    def proj(points): return [(dot(u,sub(p,origin)),dot(v,sub(p,origin))) for p in points]
    poly=clip(proj(ap),proj(bp))
    return [tuple(origin[i]+x*u[i]+y*v[i] for i in range(3)) for x,y in poly]

def section(row,z):
    """Trace actual triangle cuts; reject ambiguous or self-intersecting sections."""
    vertices=row["vertices"]
    grid=1e-7
    pts={}
    edges=set()
    for i in range(0,len(vertices),3):
        tri=vertices[i:i+3]
        need(all(abs(p[2]-z)>1e-9 for p in tri),"slice crosses shell vertex")
        cuts=[]
        for p,q in zip(tri,tri[1:]+tri[:1]):
            if (p[2]<z)==(q[2]<z):continue
            t=(z-p[2])/(q[2]-p[2])
            point=(p[0]+t*(q[0]-p[0]),p[1]+t*(q[1]-p[1]))
            key=tuple(round(x/grid) for x in point)
            pts.setdefault(key,point)
            cuts.append(key)
        if not cuts:continue
        need(len(cuts)==2 and cuts[0]!=cuts[1],"invalid cross-section segment")
        edge=tuple(sorted(cuts))
        need(edge not in edges,"duplicate cross-section segment")
        edges.add(edge)
    adj=defaultdict(set)
    for p,q in edges:
        adj[p].add(q);adj[q].add(p)
    need(len(adj)>=3 and all(len(n)==2 for n in adj.values()),"section is not one closed loop")
    first=min(adj)
    loop=[first]
    prev=None
    while True:
        nxt=min(n for n in adj[loop[-1]] if n!=prev)
        if nxt==first:break
        need(nxt not in loop,"section repeats before closure")
        prev=loop[-1];loop.append(nxt)
    need(len(loop)==len(adj),"multiple disjoint section loops")
    poly=[pts[k] for k in loop]
    if signed_area(poly)<0:poly.reverse()
    need(signed_area(poly)>AREA_EPS,"empty cross-section")
    verify_simple(poly)
    return poly

EPS=1e-9
def segments(poly):
    return list(zip(poly,poly[1:]+poly[:1]))

def orient(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])

def distance(p,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]
    den=dx*dx+dy*dy
    if den==0:return math.dist(p,a)
    t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/den))
    return math.dist(p,(a[0]+t*dx,a[1]+t*dy))

def segment_clearance(a,b,c,d):
    # Strict crossing plus endpoint contact; handles parallel and tiny edges.
    o1,o2,o3,o4=orient(a,b,c),orient(a,b,d),orient(c,d,a),orient(c,d,b)
    if o1*o2<0 and o3*o4<0:return 0.0
    return min(distance(a,c,d),distance(b,c,d),distance(c,a,b),distance(d,a,b))

def verify_simple(poly):
    es=segments(poly)
    for i,(a,b) in enumerate(es):
        need(math.dist(a,b)>EPS,"zero shell section edge")
        for j in range(i+1,len(es)):
            if j==i+1 or (i==0 and j==len(es)-1):continue
            need(segment_clearance(a,b,*es[j])>EPS,"self intersecting shell section")

def point_clearance(poly,p):
    # Even/odd rule on a verified simple polygon, not its convex hull.
    edges=segments(poly)
    dist=min(distance(p,a,b) for a,b in edges)
    if dist<=EPS:return 0.0
    inside=False
    for a,b in edges:
        if (a[1]>p[1])!=(b[1]>p[1]):
            x=a[0]+(p[1]-a[1])*(b[0]-a[0])/(b[1]-a[1])
            if p[0]<x:inside=not inside
    return dist if inside else -dist

def polygon_clearance(shell,contact):
    # All vertices inside is insufficient for a concave shell. Require
    # every contact edge to stay clear of every shell edge, too.
    p=[tuple(v[:2]) for v in contact]
    clear=min(point_clearance(shell,v) for v in p)
    if clear<=0:return clear
    return min(clear,min(segment_clearance(a,b,c,d) for a,b in segments(p) for c,d in segments(shell)))

def classify(data,diagnosis,allowed_pairs=None):
    rows={r["path"]:r for r in data["parts"]}
    cabin=rows["Superestructura"]
    top=topology(cabin["vertices"])
    need(top["boundary_edges"]==top["nonmanifold_edges"]==top["inconsistent_winding_edges"]==0 and len(top["face_components"])==1,"cabin must be a single closed consistently wound shell")
    out=[]
    for item in diagnosis["candidate_pairs"]:
        a,b=item["left"],item["right"]
        if allowed_pairs is None:
            need(a.startswith("AcabadoNavalV16/TapaServicio_") and b.startswith("AcabadoSuperestructuraV110/MarcoServicioPopa_"),"unexpected contact path")
        else:
            need((a,b) in allowed_pairs,"unexpected contact path")
        polys=[]
        for ta in faces(rows[a]):
            for tb in faces(rows[b]):
                p=intersection_polygon(ta,tb)
                if p:polys.append(p)
        need(len(polys)==item["triangle_pairs"],"exact positive area triangle pair count")
        points=[p for poly in polys for p in poly]
        need(points,"contact points")
        zmin,zmax=min(p[2] for p in points),max(p[2] for p in points)
        # Both cut planes must be strictly inside the shell longitudinally.
        zs=[p[2] for p in cabin["vertices"]]
        lo,hi=zmin-2*PLANE_EPS,zmax+2*PLANE_EPS
        need(min(zs)<lo<=hi<max(zs),"contact plane at or outside cabin longitudinal extent")
        need(not any(lo<=z<=hi for z in zs),"shell vertex changes slab topology")
        need(hi-lo<1e-5,"contact not in common transverse plane")
        sections=[section(cabin,z) for z in (lo,(lo+hi)*.5,hi)]
        # A simple section may be nonconvex. Test complete contact polygon
        # boundaries in three actual slices, without claiming continuum proof.
        margins=[polygon_clearance(poly,contact) for poly in sections for contact in polys]
        minimum=min(margins)
        out.append(dict(left=a,right=b,overlap_polygons=len(polys),overlap_area=item["intersection_area_sum"],
            plane_z=[zmin,zmax],cabin_z=[min(zs),max(zs)],slice_z=[lo,(lo+hi)*.5,hi],
            min_lateral_margin=minimum,min_longitudinal_margin=min(lo-min(zs),max(zs)-hi),
            section_vertices=[len(p) for p in sections],classification="strictly interior in three sampled opaque closed cabin sections" if minimum>1e-5 else "not proven interior"))
    return out

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inventory",type=Path)
    p.add_argument("diagnosis",type=Path)
    p.add_argument("--out",required=True,type=Path)
    a=p.parse_args()
    source=json.loads(a.inventory.read_text())
    d=json.loads(a.diagnosis.read_text())
    need(set(source["groups"])==set(d["groups"]),"geometry identities")
    result={key:classify(json.loads(payload),d["groups"][key]) for key,payload in source["groups"].items()}
    a.out.write_text(json.dumps(result,sort_keys=True,indent=2)+"\n")
    print("SERVICE_CONTACT_CLASSIFICATION",json.dumps(result,sort_keys=True))
