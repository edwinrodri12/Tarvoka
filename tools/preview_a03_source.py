#!/usr/bin/env python3
"""Independent A03 game-art silhouette review, NOT a Godot render.
Reads the source station block from the exact candidate; approximates colors and lighting.
No textures, animation, gameplay, or real-world dimensions are represented.
"""
import json, re, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

N = 560
VIEWS = {'top': (0,1,0.00001), 'front': (0,0,-1), 'side': (1,0,0),
         'three_quarter': (1,0.85,-1.3), 'bottom': (0,-1,0.00001)}
PAINT = {'SHELL': (86,97,106), 'WING': (35,117,243), 'TRIM': (32,42,51),
         'TAIL': (86,97,106), 'TIP': (69,81,93), 'ORNAMENT': (105,119,129)}


def norm(v):
    return v/np.linalg.norm(v)


def parse(source):
    result = {}
    for name in ('SHELL','WING','TRIM','TAIL','TIP'):
        block = re.search(r'const '+name+r':Array\[Vector4\]=\[([\s\S]*?)\n\]',source).group(1)
        result[name] = np.array([[float(n) for n in item.split(',')] for item in re.findall(r'Vector4\(([^)]+)\)',block)])
    return result


def loft(rows, n, axis, side=1, base=0):
    a = np.arange(n)*2*np.pi/n
    rings, centers = [], []
    for pos, center, width, height in rows:
        if axis == 2:
            ring = np.array([np.cos(a)*width, center+np.sin(a)*height, np.full(n,pos)]).T
            c = np.array([0,center,pos])
        else:
            ring = np.array([np.full(n,side*pos),base+np.sin(a)*height,center+np.cos(a)*width]).T
            c = np.array([side*pos,base,center])
        rings.append(ring); centers.append(c)
    return close_rings(np.array(rings), np.array(centers))


def close_rings(rings, centers):
    n = len(rings[0]); out=[]
    def face(a,b,c,ref):
        tri = np.array([a,b,c]); normal=np.cross(b-a,c-a)
        if normal@ref < 0: tri=tri[[0,2,1]]
        out.append(tri)
    for i in range(len(rings)-1):
        for j in range(n):
            k=(j+1)%n; a,b,c,d=rings[i,j],rings[i,k],rings[i+1,k],rings[i+1,j]
            ref=(a+b+c+d)/4-(centers[i]+centers[i+1])/2
            face(a,b,c,ref); face(a,c,d,ref)
    for i, neighbor in [(0,1),(-1,-2)]:
        for j in range(n): face(centers[i],rings[i,j],rings[i,(j+1)%n],centers[i]-centers[neighbor])
    return np.array(out)


def surface_top(tris,p):
    a,b,c=tris[:,0],tris[:,1],tris[:,2]
    e=(b-a)[:,[0,2]]; f=(c-a)[:,[0,2]]; q=p-a[:,[0,2]]
    cross=lambda x,y:x[:,0]*y[:,1]-x[:,1]*y[:,0]
    det=cross(e,f); ok=np.abs(det)>1e-7
    u=np.divide(cross(q,f),det,out=np.zeros_like(det),where=ok)
    v=np.divide(cross(e,q),det,out=np.zeros_like(det),where=ok)
    ok &= (u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)
    if not ok.any(): raise ValueError('Plaque outside surface')
    return max((a[:,1]+(b[:,1]-a[:,1])*u+(c[:,1]-a[:,1])*v)[ok])


def plaque(wing,side):
    center=np.array([side*1.015,.42]); outline=np.array([[-.10,-.055],[-.065,-.09],[.065,-.09],[.10,-.055],[.10,.055],[.065,.09],[-.065,.09],[-.10,.055]])*np.array([side,1])
    rings=[]; centers=[]
    for scale, relief in [(1,-.025),(1,.012),(.72,.026)]:
        pts=center+outline*scale
        rings.append([[p[0],surface_top(wing,p)+relief,p[1]] for p in pts])
        centers.append([center[0],surface_top(wing,center)+relief,center[1]])
    return close_rings(np.array(rings),np.array(centers))


def model(source,lod):
    rows=parse(source); n={6:8,8:10,13:24}[lod]
    meshes=[('SHELL',loft(rows['SHELL'],n,2)),('TRIM',loft(rows['TRIM'],n,2))]
    for side in [-1,1]:
        wing=loft(rows['WING'],n,0,side,.43)
        meshes.extend([('WING',wing),('TAIL',loft(rows['TAIL'],n,0,side,.51))])
        if lod==13: meshes.extend([('TIP',loft(rows['TIP'],n,0,side,.455)),('ORNAMENT',plaque(wing,side))])
    return meshes


def render(meshes, view, lod):
    direction=norm(np.array(view,dtype=float)); right=norm(np.cross([0,1,0],direction)); up=np.cross(direction,right)
    center=np.array([0,.5,0]); light=norm(np.array([-.6,1,-.8])); zbuf=np.full((N,N),-np.inf)
    img=np.full((N,N,3),[25,31,40],dtype=np.uint8)
    for name,tris in meshes:
        col=np.array(PAINT[name],float)
        if lod==13 and name=='WING': col=col*.72+np.array([104,118,129])*.28
        if lod==13 and name=='TRIM': col=np.array([69,81,93])
        for tri in tris:
            normal=norm(np.cross(tri[1]-tri[0],tri[2]-tri[0])); shade=.48+.52*max(0,normal@light)
            q=tri-center; x=N/2+q@right*N/3.5; y=N/2-q@up*N/3.5; z=q@direction
            xmin,xmax=max(0,int(np.floor(x.min()))),min(N-1,int(np.ceil(x.max())))
            ymin,ymax=max(0,int(np.floor(y.min()))),min(N-1,int(np.ceil(y.max())))
            if xmin>xmax or ymin>ymax: continue
            den=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2])
            if abs(den)<1e-9: continue
            xx,yy=np.meshgrid(np.arange(xmin,xmax+1)+.5,np.arange(ymin,ymax+1)+.5)
            a=((y[1]-y[2])*(xx-x[2])+(x[2]-x[1])*(yy-y[2]))/den
            b=((y[2]-y[0])*(xx-x[2])+(x[0]-x[2])*(yy-y[2]))/den; c=1-a-b
            depth=a*z[0]+b*z[1]+c*z[2]; sl=np.s_[ymin:ymax+1,xmin:xmax+1]; buf=zbuf[sl]
            visible=(a>=-1e-8)&(b>=-1e-8)&(c>=-1e-8)&(depth>buf)
            buf[visible]=depth[visible]; img[sl][visible]=np.clip(col*shade,0,255).astype(np.uint8)
    return Image.fromarray(img),np.isfinite(zbuf)


def run(source,out):
    out.mkdir(parents=True,exist_ok=True)
    results={}; frames={}; masks={}
    for lod in (6,8,13):
        meshes=model(source,lod); results[str(lod)]={'triangles':sum(len(t) for _,t in meshes),'parts':len(meshes)}
        for name,view in VIEWS.items():
            frames[lod,name],masks[lod,name]=render(meshes,view,lod)
    expected={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}}
    assert results==expected, results
    metrics={}
    for name in VIEWS:
        hero=masks[13,name]; metrics[name]={}
        for lod in (6,8):
            other=masks[lod,name]; metrics[name][str(lod)]=round(float((hero&other).sum()/(hero|other).sum()),5)
    sheet=Image.new('RGB',(3*N,5*(N+28)+40),(18,23,31)); d=ImageDraw.Draw(sheet)
    d.text((14,12),'A03 V1.6 | SOURCE GEOMETRY ONLY - NOT GODOT / NO PBR / NO TEXTURES',fill='white')
    for i,name in enumerate(VIEWS):
        for j,lod in enumerate((6,8,13)):
            y=40+i*(N+28); x=j*N; sheet.paste(frames[lod,name],(x,y+26)); d.text((x+12,y+6),f'{name} | LOD {lod}',fill='white')
    sheet.save(out/'silhouette_review.png')
    report={'scope':'independent stylized geometry reconstruction, no native rendering or artistic approval','inventory':results,'mask_iou_vs_hero':metrics}
    (out/'report.json').write_text(json.dumps(report,indent=2)+'\n'); print(json.dumps(report,indent=2))

if __name__=='__main__':
    run(Path(sys.argv[1]).read_text(),Path(sys.argv[2]))
