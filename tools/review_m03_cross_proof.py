"""Independently link M03 native and actual unified Studio evidence.

Historical V1.3 native receipts predate the camera gate; use the explicitly
named historical option only for those archived receipts. Never equate a PR
browser run with a public deployment.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from zipfile import ZipFile
from review_m07_cross_proof import opaque_rgb_sha

CASES={(1280,720,0),(1280,720,3),(844,390,0),(844,390,3)}
ART='scripts/ui/M03CorvetteV1.gd'
CONTROLS='scripts/ui/M03StudioControlsV1.gd'
FRAME='scripts/ui/M03StudioFrameV1.gd'
IDENTITIES={ART:'m03_source_sha256',CONTROLS:'m03_controls_sha256',FRAME:'m03_frame_sha256'}

def need(ok, why):
    if not ok:
        raise ValueError(why)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def digest(value):
    return isinstance(value,str) and bool(re.fullmatch('[a-f0-9]{64}',value))

def commit(value):
    return isinstance(value,str) and bool(re.fullmatch('[a-f0-9]{40}',value))

def read_zip(path):
    with ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and z.testzip() is None,'duplicate or corrupt ZIP')
        return {name:z.read(name) for name in names if not name.endswith('/')}

def receipt(data):
    result={}
    for line in data.decode().splitlines():
        m=re.fullmatch(r'([a-f0-9]{64})  ([A-Za-z0-9_./-]+)',line)
        need(m is not None and m[2] not in result,'malformed or duplicate source receipt')
        result[m[2]]=m[1]
    return result

def verify_native(native, historical=False):
    proof=json.loads(native['native-proof.json'])
    revision=proof.get('revision')
    need(revision in ('1.3','1.4') and proof.get('schema')==1 and proof.get('states')==135 and proof.get('frames')==24,'native revision or coverage')
    need(not historical or revision=='1.3','historical frame exception only V1.3')
    need(commit(proof.get('checkout')) and native['checkout.txt'].decode().strip()==proof['checkout'],'native checkout')
    source=receipt(native['source-sha256.txt'])
    need(source==proof['source_sha256'] and ART in source,'native source identity')
    need(sha(native['workload.json'])==proof['workload_sha256'],'native workload hash')
    frames=proof['png_sha256']
    need(isinstance(frames,dict) and len(frames)==24 and set(frames)=={n for n in native if n.endswith('.png')},'native frame inventory')
    need(all(sha(native[n])==v for n,v in frames.items()),'native PNG hash')
    controls=receipt(native['controls-audit-sha256.txt'])
    need(CONTROLS in controls,'native controls receipt absent')
    identities={ART:source[ART],CONTROLS:controls[CONTROLS]}
    if 'frame-sha256.txt' in native:
        frame=receipt(native['frame-sha256.txt'])
        need(FRAME in frame,'native camera receipt absent')
        identities[FRAME]=frame[FRAME]
    else:
        need(historical,'native camera receipt absent')
    budgets=proof['budgets']['13']
    visible=budgets['visible_triangles_D0_D4']
    need(len(visible)==5 and all(type(x) is int and x>0 for x in visible[:4]) and visible[4]==0,'native stage budgets')
    return proof,identities

def verify_web(web, native, identities, candidate, public=False, expected_manifest=None):
    manifest=json.loads(web['studio-version.json'])
    need(commit(candidate) and manifest.get('source_commit')==candidate,'browser checkout')
    need(manifest.get('m03')=='V'+native['revision'] and manifest.get('m03_status')=='EN REVISION' and manifest.get('m03_entry')=='?unidad=m03' and digest(manifest.get('bundle_sha256')),'browser identity')
    if expected_manifest is not None:
        need(manifest==expected_manifest,'public manifest differs from predeploy')
    for path,key in IDENTITIES.items():
        actual=sha(web[Path(path).name])
        need(actual==manifest.get(key),'browser source hash: '+path)
        if path in identities:
            need(actual==identities[path],'native/browser source differs: '+path)
    rows=json.loads(web['report.json'])
    need(isinstance(rows,list) and len(rows)==4,'browser case count')
    seen=set(); rgb={}; selectors=0
    for row in rows:
        key=(row.get('width'),row.get('height'),row.get('stage'))
        need(all(type(v) is int for v in key) and key in CASES and key not in seen,'browser case duplicate or unsupported')
        seen.add(key)
        width,height,stage=key
        for field,mkey in [('source_commit','source_commit'),('bundle_sha256','bundle_sha256'),('art_sha256','m03_source_sha256'),('controls_sha256','m03_controls_sha256'),('frame_sha256','m03_frame_sha256')]:
            need(row.get(field)==manifest[mkey],'browser row identity: '+field)
        url=urlsplit(row['url'])
        query=parse_qs(url.query)
        need(query.get('rev')==[candidate] and query.get('dano')==[str(stage)] and query.get('unidad',[None])[0] in ['m03','corvette','corbeta'],'browser URL identity')
        if public:
            need(url.scheme=='https' and url.hostname=='edwinrodri12.github.io' and url.path.startswith('/Tarvoka/'),'not actual public origin')
        else:
            need(url.hostname in ('127.0.0.1','localhost'),'not archived predeploy origin')
        i=row['info']
        need(row.get('errors')==[] and i.get('role')=='m03_corvette' and i.get('revision')==native['revision'] and i.get('stage')==stage and i.get('lod')==13,'browser model identity')
        need(i.get('triangles')==native['budgets']['13']['visible_triangles_D0_D4'][stage] and i.get('unexpected_alpha')==0,'native/browser geometry parity')
        need(all(i.get(k) is True for k in ('same_selector','same_viewport','controls_visible','controls_in_quick_panel','generic_animation_hidden','generic_faction_hidden','water_visible')),'browser shared controls')
        need(i.get('factions')==9 and i.get('lod_states')==3 and i.get('damage_states')==5,'browser selector inventory')
        need(i.get('visible_smoke') is (stage==3) and i.get('visible_fire') is (stage==3),'browser damage state')
        panel=i['compact_panel']
        need(panel.get('state_row') is True and panel.get('quick_actions')==2 and panel.get('min_touch_height',0)>=40 and panel.get('min_visible_ratio',0)>=0.95,'browser mobile controls clipped')
        name=f'm03-{width}-D{stage}.png'
        data=web[name]
        need(data[:8]==b'\x89PNG\r\n\x1a\n' and int.from_bytes(data[16:20],'big')==width and int.from_bytes(data[20:24],'big')==height,'browser PNG dimensions')
        need(sha(data)==row.get('png_sha256'),'browser PNG hash')
        actual=opaque_rgb_sha(data)
        need(actual==row.get('rgb_sha256'),'browser decoded RGB hash')
        rgb[key]=actual
        manual=row.get('manual_selection')
        if stage==0:
            need(isinstance(manual,dict) and manual.get('passed') is True and manual.get('route')==['m03_corvette','apc','m03_corvette'] and manual.get('input')=='canvas mouse click, arrow keys, Enter','actual shared selector absent')
            ids=[manual.get(k) for k in ('initial_model','bastion_model','returned_model')]
            need(all(isinstance(x,str) and x for x in ids) and len(set(ids))==3 and bool(manual.get('viewport_id')),'selector model lifecycle')
            selectors+=1
        else:
            need(manual is None,'unexpected selector evidence')
    need(seen==CASES and selectors==2 and len(set(rgb.values()))==4,'browser coverage or repeated decoded frames')
    return manifest,{'cases':len(seen),'manual_selectors':selectors,'rgb_receipts':len(rgb)}

def audit(native, web, candidate, public=None, historical=False):
    proof,identities=verify_native(native,historical)
    manifest,browser=verify_web(web,proof,identities,candidate)
    result={'revision':proof['revision'],'native_checkout':proof['checkout'],'candidate':candidate,'native_states':135,'native_frames':24,'verified_native_sources':len(identities),'browser':browser,'mode':'predeploy-cross-proof'}
    if public is not None:
        _,out=verify_web(public,proof,identities,candidate,public=True,expected_manifest=manifest)
        result['public']=out
        result['mode']='public-cross-proof'
    return result

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('native',type=Path)
    p.add_argument('web',type=Path)
    p.add_argument('--candidate',required=True)
    p.add_argument('--public',type=Path)
    p.add_argument('--historical-v13-no-native-frame-receipt',action='store_true')
    args=p.parse_args()
    result=audit(read_zip(args.native),read_zip(args.web),args.candidate,read_zip(args.public) if args.public else None,args.historical_v13_no_native_frame_receipt)
    print(json.dumps(result,sort_keys=True))

if __name__=='__main__':
    main()
