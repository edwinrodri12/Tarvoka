"""Independently verify exact archived ten-mode WebGL package and skin locality."""
import argparse
import json
from pathlib import Path
import re
from zipfile import ZipFile

from review_a08_pck import inspect_pack, SIX_MODE_EXTRA
from review_a08_nine_mode_archive import MODULES, verify_actor, verify_native
from review_a08_ventral_webgl_archive import (
    Archive, LAYOUTS, need, sha, diff_max, recheck_raster, verify_transfer,
)

PINS={**MODULES,'a08_skin_source_sha256':'A08VentralSkinDetailReview'}
HULL={'Airframe/Fuselage'}


def verify_skin(info,prior):
    verify_actor(prior,'aft')
    need('skin' not in prior['ventral_stack'],'skin leaked into predecessor')
    need(info['review']=='skin' and info['review_active'] is True,'wrong skin actor')
    for key in ('role','revision','same_selector','lod','stage','factions','damage_states',
                'transparent','actions','focus','visible_meshes','triangles',
                'review_extra_triangles','wing_fittings','ventral_fittings','model_holder'):
        need(info[key]==prior[key],'skin altered predecessor '+key)
    stack=info['ventral_stack']
    need(stack['requested']==stack['active']==4,'wrong skin layer')
    for key in ('relief','aft','holder'):
        need(stack[key]==prior['ventral_stack'][key],'skin changed '+key)
    proof=stack['skin']
    need(proof['active'] is True and proof['mesh_delta']==proof['triangle_delta']==0 and
         proof['materials']==1 and proof['textures']==2 and proof['size']==[256,256] and
         proof['path'] in HULL and len(proof['screen_rect'])==4,'wrong skin resources')


def verify_report(report,digest,byte_count,source,archive):
    alias=report['alias']
    width,height,kind=LAYOUTS[alias]
    need((report['width'],report['height'])==(width,height),'wrong browser size')
    baseline=report['baseline']
    need(report['restored']==baseline,'wrong restored native actor')
    transitions=report['transitions']
    need(len(transitions)==1 and transitions[0]['mode']=='skin','wrong transition')
    t=transitions[0]
    verify_skin(t['info'],baseline)
    verify_native(t['native'],kind,4)
    runtime=report['runtime']
    need(len(runtime)==3 and t['render']==runtime[1] and
         all(type(s['draws']) is int and s['draws']>=32 and type(s['delta']) is int and
             s['delta']>=16 and s['contexts']>=1 and s['lost']==0 for s in runtime),
         'invalid WebGL draw receipt')
    transfers=report['transfers']
    need(len(transfers)==3,'wrong transfer count')
    for x in transfers:verify_transfer(x,digest,byte_count,source)
    images,hashes={},{}
    for mode in ('aft','skin','restored'):
        images[mode],hashes[mode]=archive.png(f'a08-browser/ten/{alias}-{mode}.png',(width,height))
    need(diff_max(images['aft'],images['restored']).getextrema()==(0,0) and
         report['restore']==dict(changed=0,max=0),'nonexact complete frame restoration')
    locality=t['locality']
    actual=recheck_raster(images['aft'],images['skin'],images['restored'],locality,HULL)
    need(actual['outside']==0 and locality['parts'][0]['changed']==actual['inside'],
         'skin changes outside hull')
    return dict(alias=alias,size=[width,height],sha256=hashes,skin_pixels=actual['inside'],
                outside=0,restored_max=0)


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
                 for k in ('wing','ventral','relief','aft','skin')),'wrong independent source pin')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,*PINS.values()))
        need(len(compiled['resources'])==24 and e.json('a08-focal-export/pck.json')==
             dict(source_commit=source,bundle_sha256=digest,**compiled),'compiled proof mismatch')
        receipt=e.json('a08-browser/ten/receipt.json')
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
    print('PASS A08 INDEPENDENT TEN-MODE ARCHIVE',result['layouts'])
