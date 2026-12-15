#!/usr/bin/env python3
"""Admit authenticated same-run evidence for a separate API36 x86 lab build.
Not Android runtime, visual, ARM64 or production approval.
"""
import argparse
import hashlib
import json
import re
import stat
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

REPO = 'edwinrodri12/Tarvoka'
RUN = 49499786599
HEAD = '7455c54c558d9a94a50b81d1f3d09d59892db813'
SOURCE = '8926d113d8c377d0e94e1e1857d6d362918de43f'
TREE = '0984468423c336e866070c9e24fafadd1404dd10'
NAMES = {'native': 'tarvoka-3d-sfx-ost43-native-originals',
         'admission': 'tarvoka-3d-combined-package-admission'}
CAPTURES = set('active_home active_battle_initial active_battle_first active_command active_resumed active_cold_home active_cold_battle active_battle_third pending_baseline pending_selected_a pending_prepared_a pending_cancelled_a pending_native_back_a pending_committed_a pending_cold_battle pending_committed_b'.split())
FILES = {'battle-reference.json', 'pending-reference.json', 'reference-layout.json'} | {'desktop-3d-calibration/'+s+'.png' for s in CAPTURES}
JOBS = {'source', 'native', 'android / export-android-debug', 'admission'}
ROSTER = {f'test_{name} gl_compatibility exit=0' for name in (
    'safe_geometry_receipts', 'native_framebuffer_projection',
    'ost43_director_reentry_isolation', 'ost43_masters', 'ost43_native_mix',
    'ost43_mix_stress', 'ost43_playback_catalog', 'ost43_lifecycle', 'ost43',
    'live_battle_four_biomes_v20', 'mobile_safe_command_content',
    '3d_quality_audio_scope', 'sfx_populated_save_state', 'campaign_prologue',
    'official_brand_menus', 'm04_confirmed_motion_v1', 'm08_confirmed_motion_v1',
    'playable_campaign_ui', 'campaign_c02_render', 'campaign_c03_render',
    'campaign_c04_render', 'campaign_c05_render', 'audio_settings_safe_area_composition',
    'sfx_master_bus_order', 'a03_loitering_art_v1', 'android_active_battle_reference',
    'android_pending_order_reference')} | {
    'test_safe_geometry_receipts headless exit=0',
    'test_native_framebuffer_projection headless exit=0'}


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def parse(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'Duplicate JSON key: '+key)
            result[key] = value
        return result
    def bad(value):
        raise ValueError('Nonfinite JSON: '+value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=bad)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def file_sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024*1024), b''):
            h.update(chunk)
    return h.hexdigest()


def validate_metadata(run, jobs, artifacts):
    need(run['id']==RUN and run['head_sha']==HEAD and run['repository']['full_name'].lower()==REPO.lower() and run['event']=='push' and run['path']=='.github/workflows/qa-3d-sfx-ost43-native.yml' and run['status']=='completed' and run['conclusion']=='success', 'Upstream exact run not approved')
    rows = jobs['jobs']
    need(jobs['total_count']==len(rows)==len(JOBS) and {j['name'] for j in rows}==JOBS, 'Wrong upstream job roster')
    for j in rows:
        need(j['run_id']==RUN and j['head_sha']==HEAD and j['run_attempt']==run['run_attempt'] and j['status']=='completed' and j['conclusion']=='success', 'Unapproved upstream job: '+j['name'])
    rows = artifacts['artifacts']
    need(artifacts['total_count']==len(rows), 'Incomplete artifact roster')
    found = {}
    for role, name in NAMES.items():
        matches = [a for a in rows if a['name']==name]
        need(len(matches)==1, 'Missing or duplicate '+name)
        a = matches[0]
        w = a['workflow_run']
        need(a['expired'] is False and w['id']==RUN and w['head_sha']==HEAD and w['repository_id']==run['repository']['id'] and type(a['id']) is int and a['id']>0 and type(a['size_in_bytes']) is int and 0<a['size_in_bytes']<=512*1024*1024 and re.fullmatch(r'sha256:[0-9a-f]{64}',a['digest']), 'Wrong artifact provenance: '+name)
        found[role] = a
    return found


def checked_zip(path, metadata):
    need(path.stat().st_size==metadata['size_in_bytes'] and 'sha256:'+file_sha(path)==metadata['digest'], 'Artifact bytes differ: '+path.name)
    z = ZipFile(path)
    try:
        names = set()
        total = 0
        for info in z.infolist():
            n = info.filename
            p = PurePosixPath(n)
            need(n not in names and not p.is_absolute() and '\\' not in n and ':' not in n and all(x not in ('','.','..') for x in n.rstrip('/').split('/')) and not stat.S_ISLNK(info.external_attr>>16), 'Unsafe archive member')
            names.add(n)
            total += info.file_size
        need(total<=1024*1024*1024 and len(names)<=10000, 'Archive exceeds bounds')
        return z
    except BaseException:
        z.close()
        raise


def unique(z, name):
    names = [n for n in z.namelist() if PurePosixPath(n).name==name]
    need(len(names)==1, 'Missing or ambiguous member: '+name)
    return names[0]


def bounded_read(z, name):
    need(0<z.getinfo(name).file_size<=32*1024*1024, 'Invalid member extent: '+name)
    return z.read(name)


def admit(run, jobs, artifacts, native_path, admission_path, output):
    metadata = validate_metadata(run,jobs,artifacts)
    with checked_zip(admission_path,metadata['admission']) as a, checked_zip(native_path,metadata['native']) as z:
        approval = parse(bounded_read(a,unique(a,'combined.json')))
        need(approval.get('schema')==1 and approval.get('status')=='ADMITTED_COMBINED_PACKAGE_AND_DESKTOP_ONLY' and approval.get('source_commit')==SOURCE and approval.get('source_tree')==TREE and approval.get('music_resources')==43 and approval.get('sfx_resources')==67 and approval.get('a03_resources')==10 and re.fullmatch('[0-9a-f]{64}',approval.get('apk_sha256','')) and all(approval.get(k) is False for k in ('android_runtime_approved','physical_device_approved','production_approved')), 'Wrong combined admission')
        name = unique(z,'desktop-calibration-receipt.json')
        prefix = name.removesuffix('desktop-calibration-receipt.json')
        raw = bounded_read(z,name)
        need(sha(raw)==approval['calibration_sha256'], 'Calibration receipt not paired with ARM64 admission')
        cal = parse(raw)
        need(cal.get('schema')==1 and cal.get('source_commit')==SOURCE and cal.get('source_tree')==TREE and cal.get('desktop_only') is True and cal.get('physical_device_approved') is False and cal.get('production_approved') is False and set(cal['sha256'])==FILES, 'Wrong calibration identity or inventory')
        data = {}
        for n in sorted(FILES):
            value = bounded_read(z,prefix+n)
            need(sha(value)==cal['sha256'][n], 'Calibration member differs: '+n)
            data[n] = value
        identity = bounded_read(z,prefix+'identity.txt').decode().splitlines()
        need(identity==[SOURCE,TREE], 'Wrong native identity')
        results = bounded_read(z,prefix+'results.txt').decode().splitlines()
        need(len(results)==29 and set(results)==ROSTER, 'Incomplete native success receipts')
    output.mkdir(parents=True,exist_ok=False)
    for n,value in data.items():
        p=output/n
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(value)
    (output/'desktop-calibration-receipt.json').write_bytes(raw)
    receipt={'schema':1,'status':'ADMITTED_API36_LAB_INPUT_ONLY','source_commit':SOURCE,'source_tree':TREE,'upstream_run':RUN,'upstream_head':HEAD,'run_attempt':run['run_attempt'],'artifacts':{k:{'id':v['id'],'digest':v['digest'],'size':v['size_in_bytes']} for k,v in metadata.items()},'arm64_apk_sha256':approval['apk_sha256'],'calibration_sha256':sha(raw),'android_runtime_approved':False,'physical_device_approved':False,'production_approved':False}
    (output/'lab-prerequisite.json').write_text(json.dumps(receipt,indent=2)+'\n')
    return receipt


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ('run','jobs','artifacts','native','admission','output'):
        p.add_argument('--'+n,type=Path,required=True)
    a=p.parse_args()
    try:
        result=admit(parse(a.run.read_bytes()),parse(a.jobs.read_bytes()),parse(a.artifacts.read_bytes()),a.native,a.admission,a.output)
    except (ValueError,KeyError,TypeError,OSError) as e:
        p.exit(1,'FAIL API36 input: '+str(e)+'\n')
    print(result['status'])

if __name__=='__main__':
    main()
