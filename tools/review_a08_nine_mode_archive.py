"""Recompute archived nine-mode evidence without executing downloaded content."""
import argparse
import json
from pathlib import Path
import re
from zipfile import ZipFile

from review_a08_pck import inspect_pack, SIX_MODE_EXTRA
from review_a08_ventral_webgl_archive import (
    Archive, ACTIONS, LAYOUTS, PARTS, need, sha, diff_max,
    recheck_raster, verify_transfer,
)

MODULES = {
    'a08_ventral_source_sha256': 'A08VentralServiceReview',
    'a08_ventral_stack_source_sha256': 'A08VentralDetailStack',
    'a08_relief_source_sha256': 'A08VentralReliefReview',
    'a08_aft_source_sha256': 'A08AftVentralRailsReview',
}
LAYERS = {
    'relief': (2, 122, 5372, 1716, 128, 'ReviewVentralGrille'),
    'aft': (3, 124, 5564, 1908, 96, 'ReviewAftRail'),
}


def part_paths(mode):
    return {'Airframe/Fuselage/'+LAYERS[mode][5]+side for side in ('L','R')}


def verify_actor(info, mode):
    level, meshes, tris, extra = LAYERS[mode][:4] if mode in LAYERS else (1,120,5116,1460)
    need(info['role']=='bomber' and info['same_selector'] is True and
         info['review']==mode and info['review_active'] is True and
         info['focus']=='bottom' and info['lod']==13 and info['stage']==0 and
         info['transparent']==0 and info['visible_meshes']==meshes and
         info['triangles']==tris and info['review_extra_triangles']==extra,
         'wrong native actor')
    proof=info['ventral_fittings']
    need(proof['triangles']==128 and proof['new_materials']==proof['new_textures']==0 and
         proof['materials']==1 and len(proof['parts'])==4 and
         {p['path'] for p in proof['parts']}==PARTS and
         all(p['visible'] is True and p['triangles']==32 and p['uv_count']==96
             for p in proof['parts']), 'wrong ventral predecessor')
    need('wing_fittings' in info, 'missing wing predecessor')
    if level==1:
        need('ventral_stack' not in info, 'stack leaked')
        return
    stack=info['ventral_stack']
    need(stack['requested']==stack['active']==level and
         stack['holder']==info['model_holder'], 'wrong active layer')
    for key,(index,_,_,_,part_tris,_) in LAYERS.items():
        rows=stack[key]
        if index>level:
            need(rows==[], 'unexpected upper layer')
            continue
        need(len(rows)==2 and {p['path'] for p in rows}==part_paths(key) and
             all(p['triangles']==part_tris and p['uv_count']==part_tris*3 and
                 p['visible'] is True for p in rows), 'wrong fitting inventory')


def verify_native(native, kind, level):
    trace=native['trace']
    need(native['input']==kind and [x['key'] for x in trace]==ACTIONS and
         all(x['after']==x['before']+1 for x in trace), 'invalid native input')
    need(native['attack']['action']=='a08_attack' and native['attack']['peak_bay_angle']>0.5,
         'missing bay action')
    wreck, repaired=native['wreck'],native['repaired']
    need(wreck['actor']==repaired['actor'] and wreck['stage']==4 and repaired['stage']==0 and
         wreck['wing_visible']==5 and repaired['wing_visible']==6, 'wrong damage/repair')
    lods=native['lods']
    need([s['lod'] for s in lods]==[6,8,13] and
         len({repaired['actor'],*(s['actor'] for s in lods)})==4, 'wrong LOD lifecycle')
    for state in [wreck,repaired,*lods]:
        active=state['lod']==13
        need(state['ventral_requested'] is True and state['ventral_active'] is active and
             state['ventral_stack_requested']==level and
             state['ventral_stack_active']==(level if active else 0) and
             state['ventral_visible']==(4 if active else 0), 'wrong layer suspension')


def verify_report(report,digest,byte_count,source,archive):
    alias=report['alias']
    width,height,kind=LAYOUTS[alias]
    need((report['width'],report['height'])==(width,height),'incorrect layout')
    verify_actor(report['baseline'],'ventral')
    verify_actor(report['restored'],'ventral')
    transitions=report['transitions']
    need([t['mode'] for t in transitions]==list(LAYERS),'wrong transition order')
    runtime=report['runtime']
    need(len(runtime)==4 and all(type(s['draws']) is int and s['draws']>=32 and
         type(s['delta']) is int and s['delta']>=16 and s['contexts']>=1 and
         s['lost']==0 for s in runtime),'invalid WebGL evidence')
    need(len(report['transfers'])==4,'missing PCK transfer')
    for t in report['transfers']:
        verify_transfer(t,digest,byte_count,source)
    images,hashes={},{}
    for mode in ('ventral','relief','aft','restored'):
        images[mode],hashes[mode]=archive.png(f'a08-browser/nine/{alias}-{mode}.png',(width,height))
    need(diff_max(images['ventral'],images['restored']).getextrema()==(0,0) and
         report['restore']==dict(changed=0,max=0),'nonexact full-frame restoration')
    previous='ventral'
    results={}
    for index,t in enumerate(transitions):
        mode=t['mode']
        verify_actor(t['info'],mode)
        verify_native(t['native'],kind,LAYERS[mode][0])
        need(t['render']==runtime[index+1],'render receipt mismatch')
        local=t['locality']
        proof=recheck_raster(images[previous],images[mode],images[previous],local,part_paths(mode))
        need(proof['outside']==0 and all(p['changed']>0 for p in local['parts']),
             'local fitting not individually visible')
        results[mode]=dict(inside=proof['inside'],outside=proof['outside'])
        previous=mode
    return dict(alias=alias,sha256=hashes,transitions=results,restore=report['restore'])


def audit(package,evidence,source,source_dir):
    need(re.fullmatch('[a-f0-9]{40}',source),'invalid independent source pin')
    pins={key:sha((source_dir/'scripts/ui'/f'{stem}.gd').read_bytes())
          for key,stem in MODULES.items()}
    with ZipFile(package) as zp, ZipFile(evidence) as ze:
        p,e=Archive(zp),Archive(ze)
        manifest=p.json('studio-version.json')
        pack=p.get('index.pck',128*1024*1024)
        digest=sha(pack)
        need(manifest['source_commit']==source and manifest['bundle_sha256']==digest and
             all(manifest.get(k)==v for k,v in pins.items()) and
             all(manifest.get('a08_'+k+'_review')==k+'-v1'
                 for k in ('wing','ventral','relief','aft')),'manifest independent pin mismatch')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,*MODULES.values()))
        need(e.json('a08-focal-export/pck.json')==
             dict(source_commit=source,bundle_sha256=digest,**compiled),'PCK proof mismatch')
        receipt=e.json('a08-browser/nine/receipt.json')
        need(receipt['manifest']==receipt['served']==manifest and
             receipt['direct']==dict(sha256=digest,bytes=len(pack)),'browser package mismatch')
        reports=receipt['reports']
        need(len(reports)==2 and {r['alias'] for r in reports}==set(LAYOUTS),'missing layouts')
        return dict(source_commit=source,bundle_sha256=digest,bytes=len(pack),source_pins=pins,
                    compiled=compiled,transfers=8,
                    layouts=[verify_report(r,digest,len(pack),source,e) for r in reports])


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--package',required=True,type=Path)
    parser.add_argument('--evidence',required=True,type=Path)
    parser.add_argument('--source',required=True)
    parser.add_argument('--source-dir',required=True,type=Path)
    parser.add_argument('--out',required=True,type=Path)
    args=parser.parse_args()
    result=audit(args.package,args.evidence,args.source,args.source_dir)
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS A08 INDEPENDENT NINE-MODE ARCHIVE AUDIT')
