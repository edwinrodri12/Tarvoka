"""Independently verify exact archived eleven-mode WebGL package and four dorsal fittings."""
import argparse
import json
import math
from PIL import Image, ImageDraw, ImageChops
from pathlib import Path
import re
from zipfile import ZipFile

from review_a08_pck import inspect_pack, SIX_MODE_EXTRA
from review_a08_nine_mode_archive import verify_actor, verify_native
from review_a08_ten_mode_archive import PINS as PREDECESSOR_PINS
from review_a08_ventral_webgl_archive import (
    Archive, LAYOUTS, need, sha, diff_max, recheck_raster, verify_transfer,
)

PINS={**PREDECESSOR_PINS,'a08_dorsal_source_sha256':'A08DorsalControlFairingsReview'}
PARTS={f'Airframe/Wing_{side}/{support}/{name}' for side in (-1,1)
       for support,name in (('WingShell','ReviewControlActuatorInner'),
                            ('OuterWing','ReviewControlActuatorOuter'))}


def verify_dorsal(info,prior):
    need(prior['review']=='skin' and prior['focus']=='top' and prior['review_active'] is True,
         'wrong skin predecessor')
    # Reuse certified nine-mode inventory validation without treating the
    # different camera or the optional fourth layer as an aft receipt.
    old=dict(prior,review='aft',focus='bottom',ventral_stack=dict(prior['ventral_stack'],requested=3,active=3))
    old['ventral_stack'].pop('skin')
    verify_actor(old,'aft')
    p=prior['ventral_stack']
    s=p['skin']
    need(p['active']==p['requested']==4 and 'dorsal' not in p and
         s['active'] is True and s['mesh_delta']==s['triangle_delta']==0 and
         s['materials']==1 and s['textures']==2 and s['size']==[256,256] and
         s['path']=='Airframe/Fuselage','wrong skin predecessor resources')
    need(info['review']=='dorsal' and info['review_active'] is True and
         info['visible_meshes']==128 and info['triangles']==5756 and
         info['review_extra_triangles']==2100,'wrong dorsal budget')
    for key in ('role','revision','same_selector','lod','stage','factions','damage_states',
                'transparent','actions','focus','wing_fittings','ventral_fittings','model_holder'):
        need(info[key]==prior[key],'dorsal altered predecessor '+key)
    stack=info['ventral_stack']
    need(stack['requested']==stack['active']==5,'wrong dorsal layer')
    for key in ('relief','aft','skin','holder'):
        need(stack[key]==p[key],'dorsal changed '+key)
    proof=stack['dorsal']
    rows=proof['parts']
    need(proof['active'] is True and proof['triangles']==192 and
         proof['new_materials']==proof['new_textures']==0 and len(rows)==4 and
         {r['path'] for r in rows}==PARTS and all(r['triangles']==48 and
         r['uv_count']==144 and r['visible'] is True for r in rows),'wrong dorsal resources')
    return rows


def verify_dorsal_controls(native,kind):
    verify_native(native,kind,5)
    need(native['wreck']['dorsal_visible']==3 and native['repaired']['dorsal_visible']==4 and
         [s['dorsal_visible'] for s in native['lods']]==[0,0,4],
         'wrong dorsal inherited visibility')


def full_locality(before,after,restored,locality,rows,paths=PARTS,exact_outside=False):
    # Independent projection: the browser canvas fills its screenshot.
    # Verify the reported padded boxes from actual native normalized vertices.
    w,h=before.size
    boxes={p['path']:p['rect'] for p in locality['parts']}
    need(set(boxes)==paths and len(locality['parts'])==len(rows)==len(paths) and {r['path'] for r in rows}==paths,'wrong projected inventory')
    for row in rows:
        r=row['screen_rect']
        need(len(r)==4 and all(type(x) in (float,int) and math.isfinite(x) for x in r) and
             0<=r[0]<r[2]<=1 and 0<=r[1]<r[3]<=1,'invalid native projection')
        projected=[max(0,math.floor(r[0]*w)-4),max(0,math.floor(r[1]*h)-4),
                   min(w,math.ceil(r[2]*w)+4),min(h,math.ceil(r[3]*h)+4)]
        need(projected==boxes[row['path']],'projection receipt mismatch')
    actual=recheck_raster(before,after,restored,locality,paths)
    mask=Image.new('L',before.size)
    draw=ImageDraw.Draw(mask)
    for x,y,X,Y in boxes.values():draw.rectangle((x,y,X-1,Y-1),fill=255)
    delta=diff_max(before,after).point(lambda v:255 if v>(0 if exact_outside else 6) else 0)
    need(ImageChops.subtract(delta,mask).getbbox() is None and actual['outside']==0,
         'nonlocal full-frame changes')
    need(all(p['changed']>0 for p in locality['parts']) and
         sum(p['changed'] for p in locality['parts'])==actual['inside'],'invisible or overlapping fitting')
    return actual

def verify_report(report,digest,byte_count,source,archive):
    alias=report['alias']
    width,height,kind=LAYOUTS[alias]
    need((report['width'],report['height'])==(width,height),'wrong browser size')
    baseline=report['baseline']
    need(report['restored']==baseline,'wrong restored native actor')
    transitions=report['transitions']
    need(len(transitions)==1 and transitions[0]['mode']=='dorsal','wrong transition')
    t=transitions[0]
    rows=verify_dorsal(t['info'],baseline)
    verify_dorsal_controls(t['native'],kind)
    runtime=report['runtime']
    need(len(runtime)==3 and t['render']==runtime[1] and
         all(type(s['draws']) is int and s['draws']>=32 and type(s['delta']) is int and
             s['delta']>=16 and s['contexts']>=1 and s['lost']==0 for s in runtime),
         'invalid WebGL draw receipt')
    transfers=report['transfers']
    need(len(transfers)==3,'wrong transfer count')
    for x in transfers:verify_transfer(x,digest,byte_count,source)
    images,hashes={},{}
    for mode in ('skin','dorsal','restored'):
        images[mode],hashes[mode]=archive.png(f'a08-browser/eleven/{alias}-{mode}.png',(width,height))
    need(diff_max(images['skin'],images['restored']).getextrema()==(0,0) and
         report['restore']==dict(changed=0,max=0),'nonexact complete frame restoration')
    locality=t['locality']
    actual=full_locality(images['skin'],images['dorsal'],images['restored'],locality,rows)
    return dict(alias=alias,size=[width,height],sha256=hashes,dorsal_pixels=actual['inside'],
                per_part={p['path']:p['changed'] for p in locality['parts']},outside=0,restored_max=0)


def audit(package,evidence,source,source_dir):
    need(re.fullmatch('[a-f0-9]{40}',source),'invalid source pin')
    pins={k:sha((source_dir/'scripts/ui'/f'{stem}.gd').read_bytes()) for k,stem in PINS.items()}
    with ZipFile(package) as zp, ZipFile(evidence) as ze:
        p,e=Archive(zp),Archive(ze)
        manifest=p.json('studio-version.json')
        pack=p.get('index.pck',128*1024*1024)
        digest=sha(pack)
        need(manifest['source_commit']==source and manifest['bundle_sha256']==digest and
             all(manifest.get(k)==v for k,v in pins.items()) and
             all(manifest.get('a08_'+k+'_review')==k+'-v1'
                 for k in ('wing','ventral','relief','aft','skin','dorsal')),'wrong independent source pin')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,*PINS.values()))
        need(len(compiled['resources'])==26 and e.json('a08-focal-export/pck.json')==
             dict(source_commit=source,bundle_sha256=digest,**compiled),'compiled proof mismatch')
        receipt=e.json('a08-browser/eleven/receipt.json')
        need(receipt['manifest']==receipt['served']==manifest and
             receipt['direct']==dict(sha256=digest,bytes=len(pack)),'served package mismatch')
        reports=receipt['reports']
        need(len(reports)==2 and {r['alias'] for r in reports}==set(LAYOUTS),'missing layout')
        return dict(source_commit=source,bundle_sha256=digest,bytes=len(pack),source_pins=pins,
                    compiled=compiled,transfers=6,
                    layouts=[verify_report(r,digest,len(pack),source,e) for r in reports])


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--package',required=True,type=Path)
    p.add_argument('--evidence',required=True,type=Path)
    p.add_argument('--source',required=True)
    p.add_argument('--source-dir',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path)
    args=p.parse_args()
    result=audit(args.package,args.evidence,args.source,args.source_dir)
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS A08 INDEPENDENT ELEVEN-MODE ARCHIVE',result['layouts'])
