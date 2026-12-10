"""Independent twelve-mode archive proof: actual PCK, preceding dorsal and satin frames."""
import argparse
import json
from pathlib import Path
import re
from zipfile import ZipFile
from review_a08_pck import inspect_pack, SIX_MODE_EXTRA
from review_a08_eleven_mode_archive import PINS as PRIOR_PINS, verify_report as verify_eleven, full_locality
from review_a08_nine_mode_archive import verify_native
from review_a08_ventral_webgl_archive import Archive, LAYOUTS, need, sha, diff_max, verify_transfer

PINS={**PRIOR_PINS,'a08_satin_source_sha256':'A08ControlSurfaceSatinReview'}
PARTS={f'Airframe/Wing_{side}/Control/ControlShell' for side in (-1,1)}

def verify_satin(info,prior):
    need(prior['review']=='dorsal' and prior['focus']=='top' and prior['review_active'] is True and
         prior['visible_meshes']==128 and prior['triangles']==5756,'wrong dorsal predecessor')
    need(info['review']=='satin' and info['review_active'] is True,'wrong satin actor')
    need(set(info)==set(prior),'changed actor receipt keys')
    for key in set(prior)-{'review','ventral_stack'}:
        need(info[key]==prior[key],'satin changed predecessor '+key)
    p=prior['ventral_stack'];s=info['ventral_stack']
    need(p['requested']==p['active']==5 and 'satin' not in p and
         s['requested']==s['active']==6 and set(s)==set(p)|{'satin'},'wrong satin layer')
    for key in set(p)-{'requested','active'}:need(s[key]==p[key],'satin changed '+key)
    proof=s['satin'];rows=proof['parts']
    need(proof['active'] is True and proof['mesh_delta']==proof['triangle_delta']==0 and
         proof['materials']==1 and proof['textures']==2 and proof['size']==[128,128],
         'wrong satin resources')
    need(len(rows)==2 and {r['path'] for r in rows}==PARTS and all(r['triangles']==24 and
         r['uv_count']==72 and r['visible'] is True for r in rows),'wrong control inventory')
    return rows

def verify_controls(n,kind):
    verify_native(n,kind,6)
    need(n['wreck']['dorsal_visible']==3 and n['repaired']['dorsal_visible']==4 and
         [s['dorsal_visible'] for s in n['lods']]==[0,0,4],'wrong dorsal visibility')
    need(n['wreck']['satin_visible']==1 and n['repaired']['satin_visible']==2 and
         [s['satin_visible'] for s in n['lods']]==[0,0,2],'wrong satin inherited visibility')

def verify_report(report,prior,digest,byte_count,source,archive):
    alias=report['alias'];width,height,kind=LAYOUTS[alias]
    need((report['width'],report['height'])==(width,height),'wrong browser size')
    baseline=report['baseline']
    need(baseline==prior['transitions'][0]['info'],'wrong archived dorsal predecessor')
    need(report['restored']==baseline,'wrong restored native actor')
    ts=report['transitions']
    need(len(ts)==1 and ts[0]['mode']=='satin','wrong transition')
    t=ts[0];rows=verify_satin(t['info'],baseline);verify_controls(t['native'],kind)
    runtime=report['runtime']
    need(len(runtime)==3 and t['render']==runtime[1] and all(type(s['draws']) is int and
         s['draws']>=32 and type(s['delta']) is int and s['delta']>=16 and s['contexts']>=1
         and s['lost']==0 for s in runtime),'invalid WebGL draw receipt')
    need(len(report['transfers'])==3,'wrong transfer count')
    for x in report['transfers']:verify_transfer(x,digest,byte_count,source)
    images,hashes={},{}
    for mode in ('dorsal','satin','restored'):
        images[mode],hashes[mode]=archive.png(f'a08-browser/twelve/{alias}-{mode}.png',(width,height))
    old,_=archive.png(f'a08-browser/eleven/{alias}-dorsal.png',(width,height))
    need(diff_max(old,images['dorsal']).getextrema()==(0,0),'wrong archived dorsal frame')
    need(diff_max(images['dorsal'],images['restored']).getextrema()==(0,0) and
         report['restore']==dict(changed=0,max=0),'nonexact complete frame restoration')
    actual=full_locality(images['dorsal'],images['satin'],images['restored'],t['locality'],rows,PARTS,True)
    return dict(alias=alias,size=[width,height],sha256=hashes,satin_pixels=actual['inside'],
                per_part={p['path']:p['changed'] for p in t['locality']['parts']},outside=0,restored_max=0)

def audit(package,evidence,source,source_dir):
    need(re.fullmatch('[a-f0-9]{40}',source),'invalid source pin')
    pins={k:sha((source_dir/'scripts/ui'/f'{stem}.gd').read_bytes()) for k,stem in PINS.items()}
    with ZipFile(package) as zp,ZipFile(evidence) as ze:
        p,e=Archive(zp),Archive(ze)
        manifest=p.json('studio-version.json');pack=p.get('index.pck',128*1024*1024);digest=sha(pack)
        need(manifest['source_commit']==source and manifest['bundle_sha256']==digest and
             all(manifest.get(k)==v for k,v in pins.items()) and
             all(manifest.get('a08_'+k+'_review')==k+'-v1' for k in
                 ('wing','ventral','relief','aft','skin','dorsal','satin')),'wrong independent source pin')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,*PINS.values()))
        need(len(compiled['resources'])==28 and e.json('a08-focal-export/pck.json')==
             dict(source_commit=source,bundle_sha256=digest,**compiled),'compiled proof mismatch')
        result={}
        for mode in ('eleven','twelve'):
            receipt=e.json(f'a08-browser/{mode}/receipt.json')
            need(receipt['manifest']==receipt['served']==manifest and
                 receipt['direct']==dict(sha256=digest,bytes=len(pack)),'served package mismatch')
            reports=receipt['reports']
            need(len(reports)==2 and {r['alias'] for r in reports}==set(LAYOUTS),'missing layout')
            result[mode]={r['alias']:r for r in reports}
        prior=[verify_eleven(r,digest,len(pack),source,e) for r in result['eleven'].values()]
        new=[verify_report(r,result['eleven'][alias],digest,len(pack),source,e) for alias,r in result['twelve'].items()]
        return dict(source_commit=source,bundle_sha256=digest,bytes=len(pack),source_pins=pins,
                    compiled=compiled,transfers=12,predecessor=prior,layouts=new)

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--package',required=True,type=Path);p.add_argument('--evidence',required=True,type=Path)
    p.add_argument('--source',required=True);p.add_argument('--source-dir',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path);a=p.parse_args()
    r=audit(a.package,a.evidence,a.source,a.source_dir)
    a.out.write_text(json.dumps(r,indent=2)+'\n')
    print('PASS A08 INDEPENDENT TWELVE-MODE ARCHIVE',r['layouts'])
