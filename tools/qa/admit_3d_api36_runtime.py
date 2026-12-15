#!/usr/bin/env python3
"""Admit exact build-only 3D API36 artifacts for emulator calibration.

Archive provenance and byte integrity only. No Android runtime, visual,
physical-device or production approval is inferred from an admitted package.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path, PurePosixPath
import re
import stat
import shutil
import tempfile
import zipfile

SOURCE = '75ef30f14d1b49ad19ebaab19e56e376388fc97c'
TREE = '3f1d77f8e9c9b0fb4d88d88a881a19eac6c6b960'
NATIVE_RUN = 49486877587
NATIVE_HEAD = '18bd11a683c8539c30aa05e367de85e0b1fbcf97'
ATLAS_RUN = 49474813936
ATLAS_HEAD = 'fe9cac1f757515ac762057a82db0961fa5295824'
APK = 'TARVOKA-playable-emulator-qa.apk'
PAYLOAD = {APK, 'battle-reference.json', 'pending-reference.json', 'reference-layout.json',
           'native-archive-content.json', 'native-upstream-artifact.json', 'atlas-upstream-artifact.json',
           'atlas-archive-content.json', 'source_commit.txt', 'source_tree.txt', 'source.sha256',
           'harness_workflow_commit.txt'}
LAYOUT = {'schema':1,'battle_view':'3d','physical':[2280,1080],'safe_physical':[0,0,2280,1014],
          'minimum_dispatch_margin_px':8,'desktop_only':True}
CONTROLS = {
    'active': set('home end_initial menu_after_first save resume end_after_first home_relaunch end_relaunch'.split()),
    'pending': set('home end_initial select_a preview_a cancel_a restage_a confirm_a select_b preview_b home_cold unselected_b_dest select_b_cold restage_b confirm_b'.split()),
}
CAPTURES = set('active_home active_battle_initial active_battle_first active_command active_resumed active_cold_home active_cold_battle active_battle_third pending_baseline pending_selected_a pending_prepared_a pending_cancelled_a pending_native_back_a pending_committed_a pending_cold_battle pending_committed_b'.split())
LIMIT = 1024**3


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def stream_sha(stream):
    h=hashlib.sha256()
    for chunk in iter(lambda:stream.read(1024*1024),b''):
        h.update(chunk)
    return h.hexdigest()


def file_sha(path):
    with path.open('rb') as f:
        return stream_sha(f)


def digest(value, size=64):
    return isinstance(value,str) and re.fullmatch('[0-9a-f]{'+str(size)+'}',value) is not None


def unique_json(raw):
    def pairs(rows):
        out={}
        for key,value in rows:
            need(key not in out,'Duplicate JSON key: '+key)
            out[key]=value
        return out
    def bad(value):
        raise ValueError('Non-finite JSON: '+value)
    return json.loads(raw,object_pairs_hook=pairs,parse_constant=bad)


def safe_path(name):
    return (isinstance(name,str) and bool(name) and not name.startswith('/') and '\\' not in name
            and ':' not in name and all(part not in ('','.','..') for part in name.split('/'))
            and all(32<=ord(c)<127 for c in name))


def inventory(z, limit):
    rows=z.infolist()
    names=[r.filename for r in rows]
    need(len(names)==len(set(names)),'Duplicate ZIP member')
    need(sum(r.file_size for r in rows)<=limit,'ZIP expanded size exceeds bound')
    for r in rows:
        name=r.filename[:-1] if r.is_dir() else r.filename
        kind=stat.S_IFMT(r.external_attr>>16)
        need(safe_path(name) and kind in (0,stat.S_IFREG,stat.S_IFDIR) and not r.flag_bits&1,'Unsafe ZIP member: '+r.filename)
    need(z.testzip() is None,'ZIP CRC mismatch')
    return set(names)


def checksum_rows(raw):
    result={}
    for row in raw.decode('ascii').splitlines():
        m=re.fullmatch(r'([0-9a-f]{64})  (.+)',row)
        need(m is not None,'Malformed checksum row')
        value,name=m.groups()
        need(safe_path(name) and name not in result,'Duplicate or unsafe checksum path')
        result[name]=value
    return result


def upstream(raw, run, head):
    r=unique_json(raw)
    need(isinstance(r,dict) and set(r)=={'run_id','head_sha','artifact_id','digest','size'},'Wrong upstream provenance fields')
    need(type(r['run_id']) is int and r['run_id']==run and r['head_sha']==head,'Wrong upstream run identity')
    need(type(r['artifact_id']) is int and r['artifact_id']>0 and type(r['size']) is int and 0<r['size']<=LIMIT,'Invalid upstream size or ID')
    need(isinstance(r['digest'],str) and r['digest'].startswith('sha256:') and digest(r['digest'][7:]),'Invalid upstream digest')
    return r


def reference(raw, kind, expected):
    need(sha(raw)==expected,'Reference digest differs from native proof: '+kind)
    r=unique_json(raw)
    states=('initial','after_first','after_second','after_third') if kind=='active' else ('baseline','after_a','after_b')
    need(set(r)=={'schema','battle_view','canvas','physical','points',*states},'Wrong reference fields')
    need(type(r['schema']) is int and r['schema']==1 and r['battle_view']=='3d' and r['canvas']==[1520,720] and r['physical']==[2280,1080],'Wrong reference geometry or mode')
    need(isinstance(r['points'],dict) and set(r['points'])==CONTROLS[kind],'Wrong reference control roster')
    for tag,p in r['points'].items():
        need(isinstance(p,list) and len(p)==2 and all(type(x) in (int,float) and math.isfinite(x) and 0<=x<=1 for x in p),'Invalid coordinate '+tag)
        x,y=2280*p[0],1080*p[1]
        need(8<=x<2272 and 8<=y<1006 and 8<=round(x)<2272 and 8<=round(y)<1006,'Unsafe dispatch point '+tag)
    return r


def admit(path, *, archive_sha256, archive_size, build_harness):
    path=Path(path)
    need(digest(archive_sha256) and digest(build_harness,40),'Invalid expected identity')
    need(type(archive_size) is int and 0<archive_size<=LIMIT and path.stat().st_size==archive_size,'Archive size mismatch')
    need(file_sha(path)==archive_sha256,'Archive digest mismatch')
    with zipfile.ZipFile(path) as z:
        names=inventory(z,LIMIT)
        need(names==PAYLOAD|{'payload.sha256'},'Unexpected build payload roster')
        hashes=checksum_rows(z.read('payload.sha256'))
        need(set(hashes)==PAYLOAD,'Wrong payload checksum roster')
        for name,expected in hashes.items():
            with z.open(name) as f:
                need(stream_sha(f)==expected,'Payload checksum mismatch: '+name)
        for name,expected in [('source_commit.txt',SOURCE),('source_tree.txt',TREE),('harness_workflow_commit.txt',build_harness)]:
            need(z.read(name)==(expected+'\n').encode(),'Wrong identity: '+name)
        sources=checksum_rows(z.read('source.sha256'))
        need({'project.godot','scenes/Main.tscn','export_presets.cfg','scripts/ui/Main.gd','scripts/ui/Battle3DMapView.gd','scripts/ui/BattleTerrain3D.gd','scripts/ui/TouchBoard.gd','scripts/ui/SettingsHomeScreen.gd','scripts/ui/UnitSpriteAtlas.gd','tools/bake_sfx_bank.gd'}<=set(sources),'Missing source hash inventory')
        layout=unique_json(z.read('reference-layout.json'))
        need(layout==LAYOUT and type(layout['schema']) is int and layout['desktop_only'] is True,'Wrong layout scope')
        n=unique_json(z.read('native-archive-content.json'))
        need(n.get('status')=='PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY' and n.get('source_commit')==SOURCE and n.get('source_tree')==TREE and n.get('harness_commit')==NATIVE_HEAD,'Wrong native proof identity')
        need(n.get('tree_blobs')==2149 and n.get('suites')==24 and n.get('a03_frames')==28 and n.get('native_back_receipt') is True,'Incomplete native proof')
        need(all(n.get(k) is False for k in ('physical_device_approved','artistic_approval','production_approved','android_physical_calibration_approved')),'Unsupported native approval')
        captures=n.get('desktop_calibration_sha256')
        need(isinstance(captures,dict) and set(captures)==CAPTURES and all(digest(v) for v in captures.values()),'Incomplete desktop calibration roster')
        refs=n.get('safe_desktop_reference_sha256')
        need(isinstance(refs,dict) and set(refs)=={'active','pending'} and all(digest(v) for v in refs.values()),'Missing native reference digests')
        for kind,name in [('active','battle-reference.json'),('pending','pending-reference.json')]:
            reference(z.read(name),kind,refs[kind])
        a=unique_json(z.read('atlas-archive-content.json'))
        need(a.get('status')=='PASS_ATLAS_ARCHIVE_CONTENT_ONLY' and a.get('atlas_harness')==ATLAS_HEAD and a.get('frames')==128 and a.get('production_approved') is False,'Wrong atlas proof')
        need(digest(a.get('corrected_sha256')) and digest(a.get('stale_sha256')) and a['corrected_sha256']!=a['stale_sha256'],'Wrong atlas digests')
        native=upstream(z.read('native-upstream-artifact.json'),NATIVE_RUN,NATIVE_HEAD)
        atlas=upstream(z.read('atlas-upstream-artifact.json'),ATLAS_RUN,ATLAS_HEAD)
        need(native['artifact_id']!=atlas['artifact_id'],'Upstream artifact identities collide')
        # APK structure check is not signature/manifest or ELF certification.
        with tempfile.SpooledTemporaryFile(max_size=8*1024*1024) as copy:
            with z.open(APK) as stream:
                shutil.copyfileobj(stream,copy,1024*1024)
            copy.seek(0)
            with zipfile.ZipFile(copy) as apk:
                entries=inventory(apk,2*LIMIT)
                required={'AndroidManifest.xml','classes.dex','lib/x86_64/libgodot_android.so'}
                need(required<=entries and all(apk.getinfo(name).file_size>0 for name in required),'Incomplete x86 APK structure')
                need(not any(name.startswith('lib/') and len(PurePosixPath(name).parts)>1 and PurePosixPath(name).parts[1]!='x86_64' for name in entries),'Unexpected APK architecture')
    return {'status':'ADMITTED_3D_API36_BUILD_ONLY','source_commit':SOURCE,'source_tree':TREE,
            'build_harness':build_harness,'archive_sha256':archive_sha256,'archive_size':archive_size,
            'apk_sha256':hashes[APK],'payload_sha256':hashes,'native_upstream':native,'atlas_upstream':atlas,
            'emulator_runtime_approved':False,'physical_device_approved':False,'production_approved':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    p.add_argument('--archive-sha256',required=True,help='Digest from authenticated build artifact metadata')
    p.add_argument('--archive-size',required=True,type=int)
    p.add_argument('--build-harness',required=True,help='Exact successful build run head SHA')
    args=p.parse_args()
    print(json.dumps(admit(args.archive,archive_sha256=args.archive_sha256,archive_size=args.archive_size,build_harness=args.build_harness),indent=2,sort_keys=True))
