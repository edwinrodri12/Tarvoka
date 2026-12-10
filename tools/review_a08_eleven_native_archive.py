"""Independent audit of archived A08 eleven-mode native Studio captures."""
import argparse
import io
import json
import math
import re
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageDraw, ImageChops
from review_a08_ventral_webgl_archive import Archive, diff_max, need, sha

PREFIX='a08-eleven-native-studio/'
MODES=('skin_top','dorsal_top','restored_top','skin_bottom','dorsal_bottom')
PATHS={f'Airframe/Wing_{side}/{support}/{part}'
       for side in (-1,1) for support,part in
       (('WingShell','ReviewControlActuatorInner'),('OuterWing','ReviewControlActuatorOuter'))}
REQUIRED={'scripts/ui/A08DorsalControlFairingsReview.gd','scripts/ui/A08VentralSkinDetailReview.gd',
          'scripts/ui/A08VentralDetailStack.gd','scripts/ui/BastionStudioAdapter.gd',
          'tests/test_a08_five_layer_stack.gd','tests/test_a08_eleven_native_studio.gd'}


def source_pins(raw, source_dir):
    pins={}
    for line in raw.decode('ascii').splitlines():
        match=re.fullmatch(r'([a-f0-9]{64})  ((?:scripts/ui|tests)/[A-Za-z0-9_]+\.gd)',line)
        need(match is not None,'invalid source pin')
        digest,path=match.groups()
        need(path not in pins,'duplicate source pin')
        need(sha((source_dir/path).read_bytes())==digest,'source digest mismatch '+path)
        pins[path]=digest
    need(REQUIRED<=pins.keys(),'missing source pin')
    return pins


def verify_actor(info):
    need(info['role']=='bomber' and info['same_selector'] is True and
         info['review']=='dorsal' and info['review_active'] is True and
         info['lod']==13 and info['stage']==0 and info['transparent']==0 and
         info['visible_meshes']==128 and info['triangles']==5756 and
         info['review_extra_triangles']==2100 and info['factions']==8 and
         info['damage_states']==5,'wrong integrated actor')
    stack=info['ventral_stack']
    need(stack['active']==stack['requested']==5 and stack['skin']==dict(active=True,
         mesh_delta=0,triangle_delta=0,materials=1,textures=2,size=[256,256]),'wrong predecessor')
    need(len(stack['relief'])==len(stack['aft'])==2 and
         len(info['ventral_fittings']['parts'])==4 and len(info['wing_fittings']['parts'])==6,
         'missing predecessor inventory')
    dorsal=stack['dorsal']
    rows=dorsal['parts']
    need(dorsal['active'] is True and dorsal['triangles']==192 and
         dorsal['new_materials']==dorsal['new_textures']==0 and
         len(rows)==4 and {r['path'] for r in rows}==PATHS and
         all(r['visible'] is True and r['triangles']==48 and r['uv_count']==144 for r in rows),
         'wrong dorsal inventory')
    return rows


def projected_box(rect, holder, size):
    need(len(rect)==len(holder)==4 and
         all(type(v) in (int,float) and math.isfinite(v) for v in [*rect,*holder]),
         'invalid projection')
    x,y,w,h=holder
    need(0<=x<1 and 0<=y<1 and 0<w<=1-x+1e-6 and 0<h<=1-y+1e-6,
         'invalid holder')
    a,b,c,d=rect
    need(x<=a<c<=x+w and y<=b<d<=y+h,'projection out of holder')
    W,H=size
    a,b,c,d=(a-x)/w*W,(b-y)/h*H,(c-x)/w*W,(d-y)/h*H
    box=(max(0,math.floor(a)-3),max(0,math.floor(b)-3),
         min(W,math.ceil(c)+3),min(H,math.ceil(d)+3))
    need(0<box[2]-box[0]<=W/4 and 0<box[3]-box[1]<=H/4,'oversized projection')
    return box


def local_raster(before,after,restored,bottom_before,bottom_after,rows,holder):
    need(all(im.size==before.size for im in (after,restored,bottom_before,bottom_after)),
         'dimension mismatch')
    need(diff_max(before,restored).getextrema()==(0,0),'nonexact restoration')
    need(diff_max(bottom_before,bottom_after).getextrema()==(0,0),'ventral raster changed')
    delta=diff_max(before,after)
    mask=Image.new('L',before.size)
    draw=ImageDraw.Draw(mask)
    counts={}
    boxes=[]
    for row in rows:
        box=projected_box(row['screen_rect'],holder,before.size)
        a,b,c,d=box
        need(not any(max(a,x)<min(c,X) and max(b,y)<min(d,Y) for x,y,X,Y in boxes),
             'overlapping projections')
        boxes.append(box)
        counts[row['path']]=sum(delta.crop(box).histogram()[7:])
        draw.rectangle((a,b,c-1,d-1),fill=255)
    outside=ImageChops.multiply(delta,ImageChops.invert(mask))
    changed=sum(delta.histogram()[7:])
    need(outside.getextrema()==(0,0),'nonlocal raster change')
    need(changed>=100 and all(v>0 for v in counts.values()) and sum(counts.values())==changed,
         'invisible fitting or incorrect pixel count')
    return dict(changed=changed,per_part=counts,outside_max=0,restored_max=0,ventral_max=0)


def audit(path, source, source_dir, digest):
    need(re.fullmatch('[a-f0-9]{40}',source) and re.fullmatch('[a-f0-9]{64}',digest),'invalid pin')
    need(sha(path.read_bytes())==digest,'archive digest mismatch')
    with ZipFile(path) as z:
        a=Archive(z)
        pins=source_pins(a.get(PREFIX+'source.sha256',65536),source_dir)
        receipt=a.json(PREFIX+'receipt.json')
        raster=a.json(PREFIX+'raster.json')
        need(receipt['source_commit']==raster['source_commit']==source and receipt['failures']==0 and
             (receipt['restorations'],receipt['retired'],receipt['retained'])==(24,8,0),
             'wrong lifecycle receipt')
        reports=receipt['reports']
        need(len(reports)==2 and {r['layout'] for r in reports}=={'desktop','mobile'},'wrong layouts')
        names={f'{m}_{l}.png' for m in MODES for l in ('desktop','mobile')}
        need(set(raster['sha256'])==names,'wrong raster manifest')
        layouts={}
        for report in reports:
            layout=report['layout']
            info=report['selected']
            rows=verify_actor(info)
            images={}
            for mode in MODES:
                name=f'{mode}_{layout}.png'
                raw=a.get(PREFIX+name,8*1024*1024)
                need(sha(raw)==raster['sha256'][name],'PNG digest mismatch')
                with Image.open(io.BytesIO(raw)) as im:
                    need(im.format=='PNG' and 100<=im.width<=4096 and 100<=im.height<=4096,'invalid PNG')
                    images[mode]=im.convert('RGB')
            result=local_raster(*(images[m] for m in MODES),rows,info['model_holder'])
            need(raster['differences'][layout]==dict(dorsal_changed=result['changed'],
                 restored_max=0,ventral_max=0),'raster receipt mismatch')
            layouts[layout]=dict(size=list(images['skin_top'].size),**result)
        return dict(source_commit=source,archive_sha256=digest,source_pins=pins,
                    layouts=layouts,restorations=24,retired=8,retained=0,
                    scope='native viewport captures; not physical Android or WebGL')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--archive',required=True,type=Path)
    p.add_argument('--source',required=True)
    p.add_argument('--source-dir',required=True,type=Path)
    p.add_argument('--digest',required=True)
    p.add_argument('--out',required=True,type=Path)
    args=p.parse_args()
    result=audit(args.archive,args.source,args.source_dir,args.digest)
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS A08 INDEPENDENT ELEVEN NATIVE ARCHIVE',result['layouts'])
