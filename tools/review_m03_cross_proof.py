"""Independently link M03 native and actual unified Studio evidence.

Historical V1.3 native receipts predate the camera gate; use the explicitly
named historical option only for those archived receipts. Never equate a PR
browser run with a public deployment.
"""
import argparse
import hashlib
import json
import math
import re
import tarfile
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from zipfile import ZipFile
from review_m07_cross_proof import opaque_rgb_sha
from review_m01_evidence import _png_scanlines
from review_m03_evidence import budget, frame_inventory

CASES={(1280,720,0),(1280,720,3),(844,390,0),(844,390,3)}
ART='scripts/ui/M03CorvetteV1.gd'
CONTROLS='scripts/ui/M03StudioControlsV1.gd'
FRAME='scripts/ui/M03StudioFrameV1.gd'
IDENTITIES={ART:'m03_source_sha256',CONTROLS:'m03_controls_sha256',FRAME:'m03_frame_sha256'}
# Revision-specific, independently measured compact inspection contracts.
# Each state pairs ordinary mesh count, compact mesh count and triangles.
COMPACT={
    '1.23': (6448, {0:(293,229,5852),3:(318,254,6218)}),
    '1.26': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.27': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.28': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.29': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.30': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.31': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.32': (6472, {0:(297,233,5876),3:(322,258,6242)}),
    '1.33': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.34': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.35': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.36': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.37': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.38': (6496, {0:(297,233,5900),3:(322,258,6266)}),
    '1.39': (6496, {0:(297,233,5900),3:(322,258,6266)}),
}
SUPPORTED=('1.3','1.4','1.14',*COMPACT)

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

def verify_bundle(path, manifest):
    """Check actual root payload, not merely repeated manifest claims."""
    with ZipFile(path) as archive:
        need(archive.namelist()==['artifact.tar'], 'unexpected Pages archive layout')
        with archive.open('artifact.tar') as stream, tarfile.open(fileobj=stream, mode='r|') as tar:
            found={}
            for member in tar:
                name=member.name.removeprefix('./')
                if name not in ('index.pck','studio-version.json','index.html'):
                    continue
                need(member.isfile() and name not in found,'duplicate or invalid root Pages member')
                data=tar.extractfile(member)
                if name=='index.pck':
                    digestor=hashlib.sha256()
                    for chunk in iter(lambda: data.read(1024*1024), b''):
                        digestor.update(chunk)
                    found[name]=digestor.hexdigest()
                else:
                    need(member.size<=1024*1024,'unexpected Pages metadata size')
                    found[name]=data.read()
        need(set(found)=={'index.pck','studio-version.json','index.html'},'root Pages payload absent')
        need(json.loads(found['studio-version.json'])==manifest,'Pages manifest mismatch')
        need(found['index.pck']==manifest['bundle_sha256'],'actual Pages PCK hash mismatch')
        need(b'?unidad=m03' in found['index.html'],'M03 missing from public navigation')
        return found['index.pck']

def success_log(data, marker):
    log=data.decode()
    need(marker in log and 'Godot Engine v4.3' in log,'native success marker missing')
    need(not re.search(r'(?im)^\s*(?:ERROR:|SCRIPT ERROR:|Parse Error:|FAIL\b)',log),'native log failed')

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
    need(revision in SUPPORTED and proof.get('schema')==1 and proof.get('states')==135 and proof.get('frames')==24,'native revision or coverage')
    need(not historical or revision=='1.3','historical frame exception only V1.3')
    need(commit(proof.get('checkout')) and native['checkout.txt'].decode().strip()==proof['checkout'],'native checkout')
    source=receipt(native['source-sha256.txt'])
    need(source==proof['source_sha256'] and ART in source,'native source identity')
    need(sha(native['workload.json'])==proof['workload_sha256'],'native workload hash')
    workload=json.loads(native['workload.json'])
    need(budget(workload,revision)==proof['budgets'],'native recomputed budget mismatch')
    need(workload['unique_resources']==proof.get('unique_resources') and workload['instances']==proof.get('instances'),'native resource inventory mismatch')
    success_log(native['native.log'],f'PASS M03 V{revision}: 27 variants, 135 states, 24 actual native renders')
    success_log(native['controls.log'],'PASS M03 native controls: actual buttons, selectors, rebuild, delayed effects, sinking and detach')
    frames=proof['png_sha256']
    need(isinstance(frames,dict) and set(frames)==frame_inventory(revision)=={n for n in native if n.endswith('.png')},'native frame inventory')
    need(all(sha(native[n])==v for n,v in frames.items()),'native PNG hash')
    controls=receipt(native['controls-audit-sha256.txt'])
    need(CONTROLS in controls,'native controls receipt absent')
    identities={ART:source[ART],CONTROLS:controls[CONTROLS]}
    if 'frame-sha256.txt' in native:
        frame=receipt(native['frame-sha256.txt'])
        need(FRAME in frame,'native camera receipt absent')
        identities[FRAME]=frame[FRAME]
        success_log(native['frame.log'],'PASS M03 shared-camera helper: three viewport shapes, two aspect modes, four angles, stable D4 and zoom')
    else:
        need(historical,'native camera receipt absent')
    budgets=proof['budgets']['13']
    visible=budgets['visible_triangles_D0_D4']
    need(len(visible)==5 and all(type(x) is int and x>0 for x in visible[:4]) and visible[4]==0,'native stage budgets')
    if revision in COMPACT:
        allocated,states=COMPACT[revision]
        need(budgets['allocated_triangles']==allocated,'native exact compact allocation')
        need(set(source)=={ART,'tests/test_m03_corvette_v1.gd'},'native exact source inventory')
        for row in workload['states']:
            if row['lod']==13 and row['damage'] in states:
                ordinary,_,triangles=states[row['damage']]
                need(row['visible_meshes']==ordinary and row['visible_triangles']==triangles,'native exact inspection inventory')
        for faction in range(-1,8):
            success_log(native['native.log'],f'M03 COMPACT INVENTORY faction={faction} replaced=76 created=12 net=64')
        success_log(native['frame.log'],'PASS M03 precise frame: actual physical vertices, conservative FX envelope, 28 intermediate action rasters')
    if revision in ('1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39'):
        success_log(native['frame.log'],'PASS M03 visible-side impact: both flanks, two viewport sizes, eight real effect rasters and exact restoration')
    return proof,identities

def framing(info, width, height):
    def number(v):
        return type(v) in (int,float) and math.isfinite(v)
    w,h,cx,cy=(info.get(k) for k in ('width_ratio','height_ratio','center_x','center_y'))
    need(all(number(x) for x in (w,h,cx,cy)),'invalid browser frame coordinates')
    need(0<w<=0.98 and 0<h<=0.98 and max(w,h)>=0.4 and cx-w/2>=0 and cx+w/2<=1 and cy-h/2>=0 and cy+h/2<=1,'browser model clipped or undersized')
    need(type(info.get('viewport_width')) is int and 0<info['viewport_width']<=width and type(info.get('viewport_height')) is int and 0<info['viewport_height']<=height,'invalid actual viewport')
    need(type(info.get('frame_points')) is int and info['frame_points']>0,'missing model bounds')
    panel=info['compact_panel']
    need(panel.get('state_row') is True and panel.get('quick_actions')==2 and number(panel.get('min_touch_height')) and panel['min_touch_height']>=40 and number(panel.get('min_visible_ratio')) and 0.95<=panel['min_visible_ratio']<=1,'browser mobile controls clipped')

def inspection_identity(info,stage,revision):
    if revision=='1.14':
        expected={'expected_fx_alpha':11,'visible_fx_alpha':11 if stage==3 else 0,'hull_surfaces':2,'hull_normal_maps':2}
    elif revision in COMPACT:
        _,states=COMPACT[revision]
        need(stage in states,'unknown inspection stage')
        _,meshes,triangles=states[stage]
        expected={'expected_fx_alpha':18,'visible_fx_alpha':11 if stage==3 else 0,'hull_surfaces':3,'hull_normal_maps':3,
                  'static_batch_replaced':76,'static_batch_created':12,'visible_meshes':meshes,'triangles':triangles}
    else:
        return
    need(all(type(info.get(k)) is int and info[k]==v for k,v in expected.items()),'browser exact inspection inventory')
    if revision in COMPACT:
        panel=info['compact_panel']
        need(panel['min_touch_height']>=44 and panel['min_visible_ratio']>=0.97,'browser modern controls clipped')
        env=[info.get(k) for k in ('envelope_min_x','envelope_min_y','envelope_max_x','envelope_max_y')]
        need(all(type(v) in (int,float) and math.isfinite(v) for v in env),'invalid animation envelope')
        need(0<=env[0]<env[2]<=1 and 0<=env[1]<env[3]<=1,'browser animation envelope clipped')
        need(info.get('projection_method')=='physical_vertices_fx_envelope' and type(info.get('projected_vertices')) is int and
             info['projected_vertices']>=triangles*3 and type(info.get('behind_camera')) is int and info['behind_camera']==0,
             'browser projection inventory')

def browser_sources(web, identities, public=False, expected_manifest=None):
    """Public replay archives contain four captures and a report, not source copies.
    The predeploy manifest and source hashes are already verified before replay.
    Reject partially supplied source sets rather than silently falling back.
    """
    source_files={'studio-version.json',*(Path(path).name for path in IDENTITIES)}
    present=source_files.intersection(web)
    if public:
        need(isinstance(expected_manifest,dict),'public replay requires verified predeploy manifest')
        need(not present or present==source_files,'partial public source inventory')
    else:
        need(present==source_files,'missing predeploy sources')
    manifest=json.loads(web['studio-version.json']) if present else expected_manifest
    if expected_manifest is not None:
        need(manifest==expected_manifest,'public manifest differs from predeploy')
    for path,key in IDENTITIES.items():
        actual=manifest.get(key)
        need(digest(actual),'invalid browser source digest: '+path)
        if present:
            need(sha(web[Path(path).name])==actual,'browser source hash: '+path)
        if path in identities:
            need(actual==identities[path],'native/browser source differs: '+path)
    return manifest

ACTION_FILES={'healthy','navigate','stopped','attack','attack-restored','bullet','bullet-restored','explosive','explosive-restored','sinking','sunk','repaired','reset'}
ACTION_SEQUENCE=['NAVEGAR','DETENER','ATACAR','DETENER','IMPACTO','DETENER','EXPLOSIÓN','DETENER','HUNDIMIENTO','REPARAR','REINICIAR']

def action_rgb(data):
    """Decode exact cropped RGB independently of the browser receipt."""
    width,height,channels,raw=_png_scanlines(data)
    row_bytes=width*channels
    stride=row_bytes+1
    previous=bytearray(row_bytes)
    result=bytearray(width*height*3)
    for y in range(height):
        start=y*stride
        mode=raw[start]
        row=bytearray(raw[start+1:start+stride])
        if mode:
            for i in range(row_bytes):
                left=row[i-channels] if i>=channels else 0
                above=previous[i]
                corner=previous[i-channels] if i>=channels else 0
                if mode==1:
                    predictor=left
                elif mode==2:
                    predictor=above
                elif mode==3:
                    predictor=(left+above)//2
                else:
                    p=left+above-corner
                    pa,pb,pc=abs(p-left),abs(p-above),abs(p-corner)
                    predictor=left if pa<=pb and pa<=pc else above if pb<=pc else corner
                row[i]=(row[i]+predictor)&255
        if channels==4:
            need(all(v==255 for v in row[3::4]),'action framebuffer not opaque')
            rgb=bytearray(width*3)
            rgb[0::3],rgb[1::3],rgb[2::3]=row[0::4],row[1::4],row[2::4]
        else:
            rgb=row
        result[y*width*3:(y+1)*width*3]=rgb
        previous=row
    need(result!=result[:3]*(width*height),'uniform action framebuffer')
    return result

def action_delta(a,b):
    need(len(a)==len(b),'incompatible action raster')
    if a==b:
        return 0
    return sum(abs(a[i]-b[i])>3 or abs(a[i+1]-b[i+1])>3 or abs(a[i+2]-b[i+2])>3 for i in range(0,len(a),3))

def verify_actions(web,row):
    replay=row.get('action_replay')
    need(isinstance(replay,dict) and replay.get('schema')==1,'missing actual WebGL action replay')
    need(replay.get('method')=='actual Godot canvas clicks and compositor PNGs','action input method')
    manual=row['manual_selection']
    need(replay.get('model_id')==manual['returned_model'] and replay.get('viewport_id')==manual['viewport_id'],'action model or viewport identity')
    rect=replay.get('rect')
    need(rect=={'x':0,'y':48,'width':row['info']['viewport_width'],'height':672} and type(rect['width']) is int and 500<=rect['width']<=1000 and row['info']['viewport_height']==720,'action pixel crop')
    events=replay.get('events')
    need(isinstance(events,list) and [e.get('button') for e in events]==ACTION_SEQUENCE,'actual action sequence')
    serials=[e.get('serial') for e in events]
    need(all(type(n) is int for n in serials) and serials==list(range(serials[0],serials[0]+len(serials))),'action receipt sequence')
    for index,key in [(0,'wake'),(2,'flash'),(4,'bullet'),(6,'wave'),(8,'sinking')]:
        need(events[index].get('seen')==key,'missing native effect receipt')
    frames=replay.get('frames')
    need(isinstance(frames,dict) and set(frames)==ACTION_FILES,'action frame inventory')
    rgb={}; decoded={}
    for name,record in frames.items():
        file='actions/'+name+'.png'
        need(record.get('file')==file and file in web,'missing action raster')
        data=web[file]
        need(data[:8]==b'\x89PNG\r\n\x1a\n' and int.from_bytes(data[16:20],'big')==rect['width'] and int.from_bytes(data[20:24],'big')==rect['height'],'action raster dimensions')
        need(sha(data)==record.get('png_sha256'),'action PNG hash')
        decoded[name]=action_rgb(data)
        rgb[name]=sha(decoded[name])
        need(rgb[name]==record.get('rgb_sha256'),'action decoded RGB hash')
        need(type(record.get('changed_pixels')) is int and 0<=record['changed_pixels']<=rect['width']*rect['height'],'action pixel count')
    for name in frames:
        need(frames[name]['changed_pixels']==action_delta(decoded['healthy'],decoded[name]),'action recomputed pixel count')
    for name in ('stopped','attack-restored','bullet-restored','explosive-restored','repaired','reset'):
        need(rgb[name]==rgb['healthy'] and frames[name]['changed_pixels']==0,'action did not restore exact pixels')
    for name,minimum in [('navigate',100),('attack',30),('bullet',20),('explosive',50),('sinking',100),('sunk',10001)]:
        need(rgb[name]!=rgb['healthy'] and frames[name]['changed_pixels']>=minimum,'missing action pixel witness')
    need(rgb['bullet']!=rgb['explosive'] and rgb['sinking']!=rgb['sunk'],'distinct action frames required')

def verify_web(web, native, identities, candidate, public=False, expected_manifest=None):
    manifest=browser_sources(web,identities,public,expected_manifest)
    need(commit(candidate) and manifest.get('source_commit')==candidate,'browser checkout')
    need(manifest.get('m03')=='V'+native['revision'] and manifest.get('m03_status')=='EN REVISION' and manifest.get('m03_entry')=='?unidad=m03' and digest(manifest.get('bundle_sha256')),'browser identity')
    expected_png={f'm03-{width}-D{stage}.png' for width,height,stage in CASES}
    if native['revision'] in ('1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39'):
        expected_png.update('actions/'+name+'.png' for name in ACTION_FILES)
    need({n for n in web if n.endswith('.png')}==expected_png,'browser PNG inventory')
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
        need(query.get('rev')==[candidate] and query.get('dano')==[str(stage)] and query.get('unidad') in (['m03'],['corvette'],['corbeta']),'browser URL identity')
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
        framing(i,width,height)
        inspection_identity(i,stage,native['revision'])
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
            for path in ('bastion_focus','m03_focus'):
                steps=manual.get(path)
                need(isinstance(steps,list) and len(steps)>1 and all(type(x) is int for x in steps) and all(x!=y for x,y in zip(steps,steps[1:])),'missing actual selector focus progression')
            selectors+=1
            if native['revision'] in ('1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39') and width==1280:
                verify_actions(web,row)
        else:
            need(manual is None,'unexpected selector evidence')
    need(seen==CASES and selectors==2 and len(set(rgb.values()))==4,'browser coverage or repeated decoded frames')
    return manifest,{'cases':len(seen),'manual_selectors':selectors,'rgb_receipts':len(rgb)}

def audit(native, web, candidate, public=None, historical=False, bundle=None):
    proof,identities=verify_native(native,historical)
    manifest,browser=verify_web(web,proof,identities,candidate)
    result={'revision':proof['revision'],'native_checkout':proof['checkout'],'candidate':candidate,'native_states':135,'native_frames':24,'verified_native_sources':len(identities),'browser':browser,'mode':'predeploy-cross-proof'}
    if bundle is not None:
        result['verified_bundle_sha256']=verify_bundle(bundle,manifest)
    if public is not None:
        need(bundle is not None,'public cross-proof requires actual Pages bundle')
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
    p.add_argument('--bundle',type=Path,required=True,help='exact GitHub Pages artifact ZIP containing artifact.tar')
    p.add_argument('--historical-v13-no-native-frame-receipt',action='store_true')
    args=p.parse_args()
    result=audit(read_zip(args.native),read_zip(args.web),args.candidate,read_zip(args.public) if args.public else None,args.historical_v13_no_native_frame_receipt,args.bundle)
    print(json.dumps(result,sort_keys=True))

if __name__=='__main__':
    main()
