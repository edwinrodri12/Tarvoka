#!/usr/bin/env python3
"""Independent source-derived A03 decorative albedo review. Not Godot/PBR.
Uses previous geometry reconstruction, exact procedural color formulas, neutral plaque (official crest unavailable), approximate lighting and UV filtering.
"""
from pathlib import Path
import sys,json,hashlib
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import preview_a03_source as g

PALETTE=['#2375F3','#E52932','#34C742','#F3BE26','#A34BEC','#ED851D','#19BDD3','#AEB5C2']
NAMES=['Alianza Norte','Pacto Escarlata','Unión Verde','Confederación Solar','Sindicato Violeta','Legión Ámbar','Dominio Turquesa','Orden Ónix']
ART='9286634869fbd7375d68de4a96759ae3690b0b99'; STYLE='0d2827dc64991655826ba59a03a86c6bf4c7fc83'; COMMIT='2166667f7f7e3394bcf170c4076c276ed40395e0'

def rgb(s): return np.array([int(s[i:i+2],16) for i in (1,3,5)])/255.
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def pd(x,y,cx,cy,hx,hy,ch):
    qx=np.abs(x-cx)-hx;qy=np.abs(y-cy)-hy
    return np.maximum(np.maximum(qx,qy),(qx+qy+ch)*.70710678)
def mask(x,y,k):
    u=np.abs(x-64)
    if k=='wing':return np.minimum(pd(u,y,16.5,62,7.5,10,3),pd(u,y,38,83,5.5,5.5,2.5))
    if k=='trim':return pd(x,y,64,53,4.8,17,2)
    return np.minimum(pd(u,y,4.4,24,3.2,8,2),np.minimum(pd(u,y,6.5,59,3.2,17,2),pd(u,y,4.4,94,3,10,2)))
def atlas(k):
    y,x=np.mgrid[:256,:256]; grain=((x*11+y*17+x*y*3)%13)/255.;p=(x+.5)*.5;q=(y+.5)*.5
    band=np.abs(p-64);d=mask(p,q,k)
    if k=='roughness':d=np.minimum(mask(p,q,'shell'),np.minimum(mask(p,q,'wing'),mask(p,q,'trim')))
    inset=1-smooth(-.65,.15,d);groove=1-smooth(.18,.72,np.abs(d));rim=1-smooth(.1,.8,np.abs(d+1.3));weather=grain*rim*3
    if k=='roughness':return np.clip(np.stack([.84-.30*inset+.15*groove+grain,.42+.44*rim+.19*inset-weather,np.ones_like(p)],-1),0,1)
    v=np.full_like(p,.93)
    if k=='wing':v=np.select([(band>=28)&(band<=31.5),(band>31.5)&(band<=33.5),band>33.5],[.31,.99,.62],default=.80)
    elif k=='trim':v=np.where(band>5,.62,.92)
    v=np.clip(v-grain+.09*inset-.29*groove+.19*rim-.24*weather,0,1)
    return np.clip(np.stack([v,v-.025*rim,v-.06*rim],-1),0,1)

def raster(meshes,view,size=640):
    direction=g.norm(np.array(view,dtype=float)); right=g.norm(np.cross([0,1,0],direction));up=np.cross(direction,right)
    zbuf=np.full((size,size),-np.inf);parts=np.full((size,size),-1,dtype=int);normals=np.zeros((size,size,3));uv=np.zeros((size,size,2))
    for k,(name,tris) in enumerate(meshes):
        # Continuous normals approximated by angle-independent vertex averaging; cap hard edges are not reproduced.
        fs=np.cross(tris[:,1]-tris[:,0],tris[:,2]-tris[:,0]); fs/=np.linalg.norm(fs,axis=1)[:,None]
        sums={}
        for i,tri in enumerate(tris):
            for p in tri:
                key=tuple(np.round(p,8)); sums[key]=sums.get(key,np.zeros(3))+fs[i]
        for i,tri in enumerate(tris):
            q=tri-np.array([0,.47,0]); x=size/2+q@right*size/3.55; y=size/2-q@up*size/3.55;z=q@direction
            xmin,xmax=max(0,int(np.floor(x.min()))),min(size-1,int(np.ceil(x.max())));ymin,ymax=max(0,int(np.floor(y.min()))),min(size-1,int(np.ceil(y.max())))
            if xmin>xmax or ymin>ymax:continue
            den=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2])
            if abs(den)<1e-9:continue
            xx,yy=np.meshgrid(np.arange(xmin,xmax+1)+.5,np.arange(ymin,ymax+1)+.5)
            a=((y[1]-y[2])*(xx-x[2])+(x[2]-x[1])*(yy-y[2]))/den;b=((y[2]-y[0])*(xx-x[2])+(x[0]-x[2])*(yy-y[2]))/den;c=1-a-b
            depth=a*z[0]+b*z[1]+c*z[2];sl=np.s_[ymin:ymax+1,xmin:xmax+1];buf=zbuf[sl];ok=(a>=-1e-8)&(b>=-1e-8)&(c>=-1e-8)&(depth>buf)
            if not ok.any():continue
            weights=np.stack([a[ok],b[ok],c[ok]],-1); p=weights@tri
            ns=np.array([g.norm(sums[tuple(np.round(v,8))]) for v in tri]) if name!='ORNAMENT' else np.tile(fs[i],(3,1));nn=weights@ns;nn/=np.maximum(np.linalg.norm(nn,axis=1)[:,None],1e-10)
            buf[ok]=depth[ok];parts[sl][ok]=k;normals[sl][ok]=nn;uv[sl][ok]=np.stack([.5+p[:,0]*.29,.5+p[:,2]*.35],-1)
    return parts,normals,uv,direction

def sample(a,uv):
    p=np.clip(uv*256-.5,0,255); x,y=p[:,0],p[:,1];x0=x.astype(int);y0=y.astype(int);x1=np.minimum(x0+1,255);y1=np.minimum(y0+1,255);dx=(x-x0)[:,None];dy=(y-y0)[:,None]
    return (a[y0,x0]*(1-dx)+a[y0,x1]*dx)*(1-dy)+(a[y1,x0]*(1-dx)+a[y1,x1]*dx)*dy

def shade(meshes,data,faction,atlases,texture=True):
    parts,normals,uv,view=data; img=np.full((*parts.shape,3),[27,34,44],dtype=np.uint8)
    l1=g.norm(np.array([-.6,1,-.8]));l2=g.norm(np.array([.7,.8,1]));h=g.norm(l1+view)
    colors={'SHELL':rgb('#56616a'),'TAIL':rgb('#56616a'),'WING':rgb(PALETTE[faction])*.72+rgb('#687681')*.28,'TRIM':rgb('#45515d'),'TIP':rgb('#45515d'),'ORNAMENT':rgb('#697781')}
    for k,(name,_) in enumerate(meshes):
        sel=parts==k
        if not sel.any():continue
        n=normals[sel]; u=uv[sel]; color=np.tile(colors[name],(len(n),1));kind={'SHELL':'shell','TAIL':'shell','WING':'wing','TRIM':'trim','TIP':'trim'}.get(name)
        rough=np.full(len(n),.76)
        if texture and kind:
            color*=sample(atlases[kind],u);rough=sample(atlases['roughness'],u)[:,0]
        # Approximate display illumination, not Godot BRDF, not the actual normal map.
        illum=.55+.43*np.maximum(n@l1,0)+.22*np.maximum(n@l2,0)
        shine=.12*np.maximum(n@h,0)**(8+40*(1-rough)); color=color*illum[:,None]+shine[:,None]
        img[sel]=np.clip(color*255,0,255).astype(np.uint8)
    return Image.fromarray(img)

def git_blob(data):
    return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()

def verified_source(root, art_blob=ART, style_blob=STYLE):
    ui=Path(root)/'scripts/ui'
    art=(ui/'A03LoiteringArtV1.gd').read_bytes()
    style=(ui/'VisualStyle.gd').read_bytes()
    if git_blob(art)!=art_blob or git_blob(style)!=style_blob:
        raise ValueError('A03 preview requires the exact reviewed art and palette blobs')
    return art.decode('utf-8')

def run(source,out):
    out=Path(out);out.mkdir(parents=True,exist_ok=True)
    meshes=g.model(source,13)
    assert sum(len(t) for _,t in meshes)==2016 and len(meshes)==10
    atlases={k:atlas(k) for k in ('shell','wing','trim','roughness')}
    for k,a in atlases.items(): Image.fromarray(np.round(a*255).astype(np.uint8)).save(out/(k+'_atlas.png'))
    data=raster(meshes,(1,.85,-1.3)); top=raster(meshes,(0,1,.00001));
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',22); small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
    def sheet(name,title,items,cols,cell):
        w,h=cell; rows=(len(items)+cols-1)//cols; im=Image.new('RGB',(cols*w,80+rows*(h+32)),(18,23,31));d=ImageDraw.Draw(im);d.text((14,8),title,font=font,fill='white');d.text((14,39),'Reconstrucción independiente · sin render Godot, sin escudos originales ni normales PBR',font=small,fill='#c3cbd5')
        for i,(label,frame) in enumerate(items):
            x=(i%cols)*w;y=80+(i//cols)*(h+32);d.text((x+12,y+4),label,font=small,fill='white');im.paste(frame.resize((w,h),Image.Resampling.LANCZOS),(x,y+30))
        im.save(out/name)
    textured=shade(meshes,data,0,atlases);flat=shade(meshes,data,0,atlases,False);topimage=shade(meshes,top,0,atlases)
    sheet('acabado.png','A03 V1.6 — lectura del acabado procedural',[('Sin mapas de color',flat),('Con mapas de color',textured),('Vista superior',topimage)],3,(480,480))
    variants=[shade(meshes,data,i,atlases) for i in range(8)]
    sheet('facciones.png','A03 V1.6 — ocho colores oficiales',list(zip(NAMES,variants)),4,(340,340))
    wingmask=np.isin(data[0],[i for i,(name,_) in enumerate(meshes) if name=='WING']);means=[np.asarray(im)[wingmask].mean(axis=0) for im in variants]
    metrics={'source_commit':COMMIT,'art_blob':ART,'visual_style_blob':STYLE,'scope':'independent approximate albedo reconstruction, not native, no artistic approval','triangles':2016,'parts':10,'atlas_dimensions':[256,256],'visible_wing_pixels':int(wingmask.sum()),'min_mean_faction_rgb_distance':float(min(np.linalg.norm(a-b) for i,a in enumerate(means) for b in means[i+1:])),'atlas_unique_rgb':{k:int(len(np.unique(np.round(a*255).astype(np.uint8).reshape(-1,3),axis=0))) for k,a in atlases.items()},'files':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(out.glob('*.png'))}}
    (out/'review.json').write_text(json.dumps(metrics,indent=2)+'\n');print(json.dumps(metrics,indent=2))
if __name__=='__main__':
    if len(sys.argv)!=3: raise SystemExit('Usage: preview_a03_finish.py CANDIDATE_ROOT OUT')
    run(verified_source(sys.argv[1]),Path(sys.argv[2]))
