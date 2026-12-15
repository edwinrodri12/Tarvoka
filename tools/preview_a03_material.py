#!/usr/bin/env python3
"""Independent A03 game-art preview with source-derived maps and approximate BRDF.
No Godot, official crests, native animation, or artistic approval.
"""
import hashlib,json,sys
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import preview_a03_finish as f
import preview_a03_source as g


def normalize(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)


def height(x,y):
    d=np.minimum(f.mask(x,y,'shell'),np.minimum(f.mask(x,y,'wing'),f.mask(x,y,'trim')))
    return .13*(1-f.smooth(-.65,.15,d))-.16*(1-f.smooth(.18,.72,np.abs(d)))+.09*(1-f.smooth(.1,.8,np.abs(d+1.3)))+.008*np.sin(x*1.7)*np.sin(y*1.3)


def normal_atlas():
    y,x=np.mgrid[:258,:258];h=height((x-.5)*.5,(y-.5)*.5)
    dx=h[1:-1,2:]-h[1:-1,:-2];dy=h[2:,1:-1]-h[:-2,1:-1]
    y,x=np.mgrid[:256,:256];p=(x+.5)*.5;q=(y+.5)*.5
    assert np.array_equal(dx,height(p+.5,q)-height(p-.5,q))
    assert np.array_equal(dy,height(p,q+.5)-height(p,q-.5))
    n=normalize(np.stack([-dx,-dy,np.ones_like(dx)],-1))
    return np.round((n*.5+.5)*255).astype(np.uint8),n


def srgb_to_linear(c):return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def linear_to_srgb(c):return np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,0)**(1/2.4)-.055)
def dot(a,b):return np.sum(a*b,axis=-1)


def neutral_plaque():
    y,x=np.mgrid[:64,:64];grain=((x*7+y*11+x*y)%9)/255.;base=f.rgb('#697781');im=base+(1-base)*(.08-grain[...,None]);glyphs=['01110 10001 10001 11111 10001 10001 10001','01110 10001 10011 10101 11001 10001 01110','11110 00001 00001 01110 00001 00001 11110'];count=0
    for letter,glyph in enumerate(glyphs):
        for row,pattern in enumerate(glyph.split()):
            for col,bit in enumerate(pattern):
                if bit=='1': im[47+row,23+letter*6+col]=f.rgb('#d0d7dc');count+=1
    assert count==52
    return np.round(im*255).astype(np.uint8)


def sample_small(a,uv):
    h,w=a.shape[:2];p=np.clip(uv*np.array([w,h])-.5,[0,0],[w-1,h-1]);x,y=p[:,0],p[:,1];x0=x.astype(int);y0=y.astype(int);x1=np.minimum(x0+1,w-1);y1=np.minimum(y0+1,h-1);dx=(x-x0)[:,None];dy=(y-y0)[:,None]
    return (a[y0,x0]*(1-dx)+a[y0,x1]*dx)*(1-dy)+(a[y1,x0]*(1-dx)+a[y1,x1]*dx)*dy


def shade(meshes,data,faction,atlases,normalmap,plaque,stage=0,normal_detail=True):
    parts,normals,uv,view=data;img=np.full((*parts.shape,3),[27,34,44],dtype=np.uint8)
    damage=[0,.12,.30,.52,.72][stage];tone=f.rgb('#171719');colors={'SHELL':f.rgb('#56616a'),'TAIL':f.rgb('#56616a'),'WING':f.rgb(f.PALETTE[faction])*.72+f.rgb('#687681')*.28,'TRIM':f.rgb('#45515d'),'TIP':f.rgb('#45515d'),'ORNAMENT':np.ones(3)}
    for k,(name,tri) in enumerate(meshes):
        sel=parts==k
        if not sel.any():continue
        n=normals[sel].copy();u=uv[sel];kind={'SHELL':'shell','TAIL':'shell','WING':'wing','TRIM':'trim','TIP':'trim'}.get(name);base=colors[name]*(1-damage)+tone*damage
        rough0,metal0,metal1={'shell':(.76,.52,.08),'wing':(.69,.32,.06),'trim':(.58,.66,.10),None:(.62,.28,.08)}[kind]
        rough=np.full(len(n),rough0*(1-damage)+.98*damage);metal=np.full(len(n),metal0*(1-damage)+metal1*damage);col=np.tile(base,(len(n),1))
        if kind:
            col*=sample_small(atlases[kind],u);packed=sample_small(atlases['roughness'],u);rough*=packed[:,0];metal*=packed[:,1]
            if normal_detail:
                detail=sample_small(normalmap,u)*2-1;detail[:,:2]*=.55;detail=normalize(detail)
                tangent=np.array([1.,0.,0.])-n*n[:,0,None];bad=dot(tangent,tangent)<1e-6;tangent[bad]=np.array([0.,0.,-1.])+n[bad]*n[bad,2,None];tangent=normalize(tangent)
                bitangent=np.cross(n,tangent);bitangent*=np.where(bitangent[:,2]>=0,1,-1)[:,None]
                n=normalize(tangent*detail[:,0,None]+bitangent*detail[:,1,None]+n*detail[:,2,None])
        else:
            side=np.sign(tri[:,:,0].mean());pos_x=(u[:,0]-.5)/.29;pos_z=(u[:,1]-.5)/.35
            decal_uv=np.clip(np.stack([.5+(pos_x-side*1.015)/.20,.5+(pos_z-.42)/.18],-1),0,1)
            col*=sample_small(plaque,decal_uv)
        # Deliberately approximate display model: two directional lights, GGX-like lobe, ambient.
        col=srgb_to_linear(np.clip(col,0,1));metal=np.clip(metal,0,1);rough=np.clip(rough,.08,1);nv=np.maximum(dot(n,view),.01);f0=.04*(1-metal[:,None])+col*metal[:,None]
        total=col*(.29+.1*np.clip(n[:,1],0,1))[:,None]
        for l,power in [(normalize(np.array([-.6,1,-.8])),2.4),(normalize(np.array([.7,.8,1.])),1.2)]:
            h=normalize(l+view);nl=np.maximum(dot(n,l),0);nh=np.maximum(dot(n,h),0);vh=max(float(h@view),0);alpha=rough**2;a2=alpha**2;D=a2/(np.pi*np.maximum((nh*nh*(a2-1)+1)**2,1e-8));kappa=(rough+1)**2/8;G=(nv/(nv*(1-kappa)+kappa))*(nl/(nl*(1-kappa)+kappa));F=f0+(1-f0)*(1-vh)**5;spec=D[:,None]*G[:,None]*F/np.maximum(4*nv*nl,1e-8)[:,None];diff=(1-F)*(1-metal[:,None])*col/np.pi;total+=(diff+spec)*nl[:,None]*power
        img[sel]=np.round(np.clip(linear_to_srgb(total),0,1)*255).astype(np.uint8)
    return Image.fromarray(img)


def sheet(path,title,items,cols,cell):
    w,h=cell;rows=(len(items)+cols-1)//cols;im=Image.new('RGB',(cols*w,76+rows*(h+31)),(18,23,31));d=ImageDraw.Draw(im);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',21);small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',14);d.text((14,7),title,font=font,fill='white');d.text((14,36),'Reconstrucción independiente · iluminación aproximada · sin Godot ni escudos oficiales',font=small,fill='#c3cbd5')
    for i,(label,frame) in enumerate(items):
        x=i%cols*w;y=76+i//cols*(h+31);d.text((x+10,y+4),label,font=small,fill='white');im.paste(frame.resize((w,h),Image.Resampling.LANCZOS),(x,y+28))
    im.save(path)


def run(source,out):
    out=Path(out);out.mkdir(parents=True,exist_ok=True);meshes=g.model(source,13);assert (len(meshes),sum(len(t) for _,t in meshes))==(10,2016)
    nmap,raw=normal_atlas();plaque=neutral_plaque();Image.fromarray(nmap).save(out/'normal_atlas.png');Image.fromarray(plaque).save(out/'placa_neutra.png')
    atlases={k:np.round(f.atlas(k)*255)/255 for k in ('shell','wing','trim','roughness')};data=f.raster(meshes,(1,.85,-1.3),640);top=f.raster(meshes,(0,1,.00001),640);nmap=nmap/255.;plaque=plaque/255.
    a=shade(meshes,data,0,atlases,nmap,plaque,normal_detail=False);b=shade(meshes,data,0,atlases,nmap,plaque);t=shade(meshes,top,0,atlases,nmap,plaque);sheet(out/'relieve.png','A03 V1.6 — acabado y relieve procedural',[('Sin normales de detalle',a),('Con normales de detalle',b),('Vista superior',t)],3,(480,480))
    damage=[shade(meshes,data,0,atlases,nmap,plaque,stage=i) for i in range(4)];sheet(out/'desgaste.png','A03 V1.6 — degradación de materiales (sin efectos)',[(f'D{i} · material',x) for i,x in enumerate(damage)],4,(350,350))
    variants=[shade(meshes,data,i,atlases,nmap,plaque) for i in range(8)];sheet(out/'facciones.png','A03 V1.6 — lectura de facción con relieve',list(zip(f.NAMES,variants)),4,(340,340))
    # Pixel metrics at illustrative downsample sizes, not measured in-game camera.
    mask=data[0]>=0;diff=np.abs(np.asarray(a).astype(float)-np.asarray(b).astype(float))[mask];small=[]
    for size in [64,96,128,256]:
        m=np.asarray(Image.fromarray(mask.astype(np.uint8)*255).resize((size,size),Image.Resampling.LANCZOS))>128
        pixels=[np.asarray(v.resize((size,size),Image.Resampling.LANCZOS)).astype(float) for v in variants];means=[p[m].mean(axis=0) for p in pixels];small.append({'canvas_pixels':size,'model_pixels':int(m.sum()),'min_mean_rgb_distance':round(float(min(np.linalg.norm(x-y) for i,x in enumerate(means) for y in means[i+1:])),3)})
    report={'source_commit':f.COMMIT,'art_blob':f.ART,'scope':'approximate independent material raster; no native runtime or official crest; no artistic approval','geometry':{'parts':10,'triangles':2016},'exact_cached_gradients':65536,'normal_z_min':float(raw[:,:,2].min()),'normal_detail_mean_abs_rgb_change':float(diff.mean()),'normal_detail_changed_pixels':int((diff.max(axis=1)>2).sum()),'illustrative_downsample':small,'files':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(out.glob('*.png'))}}
    (out/'report.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
if __name__=='__main__':
    if len(sys.argv)!=3: raise SystemExit('Usage: preview_a03_material.py CANDIDATE_ROOT OUT')
    run(f.verified_source(sys.argv[1]),Path(sys.argv[2]))
