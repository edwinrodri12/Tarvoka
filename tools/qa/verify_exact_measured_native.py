"""Admit focused desktop QA evidence only, never Android or release approval."""
import argparse
import datetime as dt
import hashlib
import json
import re
import stat
from pathlib import Path
import zipfile

REPO = 'edwinrodri12/Tarvoka'
REPO_ID = 1450879714
BRANCH = 'qa/audit-exact-integrated-measured-20261215'
WORKFLOW = 'TARVOKA exact integrated measured 3D regression'
HARNESS = 'cfcd20d2eefa3887f13d4fb7fcf079e3a2d35a75'
SOURCE = '5605a1ac588d24e814bd395d91dd0b278434c068'
TREE = 'de606a0ebdb9fbaaf1e0b63093ce0b7793b81f37'
ARTIFACT = 'exact-integrated-measured-native-not-release'
LIMIT = 64*1024*1024
LIMITS = 'Native desktop only; no emulator, physical-device, visual or production approval'
SUITES = {
    ('test_safe_geometry_receipts','headless'):'SAFE_GEOMETRY_CONTRACT checks=27 failures=0',
    ('test_safe_geometry_receipts','gl_compatibility'):'SAFE_GEOMETRY_CONTRACT checks=27 failures=0',
    ('test_android_3d_safe_receipt_identity','gl_compatibility'):'PASS distinct 2D/3D safe HUD and measured command overlay lifecycle',
    ('test_mobile_safe_command_content','gl_compatibility'):'PASS safe command reopen and clear restore original style and preserve live board authority',
}
FILES = {'identity.txt','limits.txt','host.log','host-optimized.log','engine.txt','ost43-originals.json','ost43.log','import.log','bake.log','atlas.log','reimport.log','results.tsv'} | {n+'-'+m+'.log' for n,m in SUITES}


def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def stamp(value):
    t=dt.datetime.fromisoformat(value.replace('Z','+00:00'))
    need(t.tzinfo is not None,'Missing timestamp offset')
    return t


def metadata(run,jobs,artifacts):
    rid=run['id']; attempt=run['run_attempt']
    need(type(rid) is int and rid>0 and type(attempt) is int and attempt>0,'Bad run identity')
    need(run['repository']['id']==REPO_ID and run['repository']['full_name'].lower()==REPO.lower() and run['head_sha']==HARNESS and run['head_branch']==BRANCH and run['name']==WORKFLOW and run['event']=='push' and run['status']=='completed' and run['conclusion']=='success','Wrong or unfinished exact run')
    need(jobs['total_count']==len(jobs['jobs'])==1,'Wrong job inventory')
    j=jobs['jobs'][0]
    need(j['run_id']==rid and j['run_attempt']==attempt and j['head_sha']==HARNESS and j['name']=='native' and j['status']=='completed' and j['conclusion']=='success' and type(j['id']) is int and j['id']>0,'Wrong native job')
    need(artifacts['total_count']==len(artifacts['artifacts'])==1,'Wrong artifact inventory')
    a=artifacts['artifacts'][0]; o=a['workflow_run']
    need(a['name']==ARTIFACT and a['expired'] is False and o['id']==rid and o['repository_id']==REPO_ID and o['head_sha']==HARNESS,'Wrong artifact origin')
    need(stamp(j['started_at'])<=stamp(a['created_at'])<=stamp(j['completed_at']),'Artifact outside exact attempt')
    need(type(a['id']) is int and a['id']>0 and type(a['size_in_bytes']) is int and 0<a['size_in_bytes']<=LIMIT and re.fullmatch(r'sha256:[0-9a-f]{64}',a['digest']),'Bad archive identity')
    return {'run_id':rid,'run_attempt':attempt,'job_id':j['id'],'artifact_id':a['id'],'size':a['size_in_bytes'],'sha256':a['digest'][7:]}


def verify(path,identity):
    path=Path(path)
    need(path.stat().st_size==identity['size']<=LIMIT,'Archive size mismatch')
    need(hashlib.sha256(path.read_bytes()).hexdigest()==identity['sha256'],'Archive digest mismatch')
    with zipfile.ZipFile(path) as z:
        rows=z.infolist()
        need(len(rows)==len(FILES) and {r.filename for r in rows}==FILES,'Archive inventory mismatch')
        need(sum(r.file_size for r in rows)<=LIMIT and all(0<r.file_size<=LIMIT and not r.is_dir() and not r.flag_bits&1 and stat.S_IFMT(r.external_attr>>16) in (0,stat.S_IFREG) for r in rows),'Unsafe ZIP member')
        need(z.testzip() is None,'Archive CRC failure')
        raw={r.filename:z.read(r) for r in rows}
    logs={k:v.decode('utf-8',errors='strict') for k,v in raw.items()}
    need(logs['identity.txt'].splitlines()==[SOURCE,TREE] and logs['limits.txt'].splitlines()==[LIMITS] and logs['engine.txt'].splitlines()==['4.3.stable.official.77dcf97d8'],'Source, scope or engine mismatch')
    need(not any(re.search(r'SCRIPT ERROR:|Parse Error:|Import failed|Assertion failed',v,re.I) for k,v in logs.items() if k.endswith('.log')),'Engine failure recorded')
    def receipt(file,pattern):
        need(sum(re.fullmatch(pattern,line) is not None for line in logs[file].splitlines())==1,'Missing/duplicate receipt: '+file)
    for f in ('host.log','host-optimized.log'):
        receipt(f,r'Ran 7 tests in [0-9.]+s');receipt(f,'OK')
    receipt('ost43.log',r'PASS OST43 exact masters: 43 tracks, [0-9.]+s, [1-9][0-9]* bytes')
    receipt('bake.log',re.escape('PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes'))
    receipt('atlas.log',r'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at \(768, 1536\); sha256 [0-9a-f]{64}')
    ost=json.loads(logs['ost43-originals.json']); tracks=ost['tracks']
    need(ost['count']==len(tracks)==43 and len({t['id'] for t in tracks})==43 and all(re.fullmatch(r'[0-9a-f]{64}',t['sha256']) and t['channels']==2 and t['rate']==44100 for t in tracks),'Wrong soundtrack receipt')
    expected={'PASS\t'+n+'\t'+m for n,m in SUITES}; actual=logs['results.tsv'].splitlines()
    need(len(actual)==len(expected) and set(actual)==expected,'Wrong native suite results')
    for (n,m),pattern in SUITES.items():receipt(n+'-'+m+'.log',re.escape(pattern))
    return dict(identity,status='EXACT_FOCUSED_DESKTOP_ONLY',source_commit=SOURCE,source_tree=TREE,harness_commit=HARNESS,suites=4,host_tests_per_mode=7,evidence_sha256={k:hashlib.sha256(v).hexdigest() for k,v in sorted(raw.items())},runtime_approved=False,visual_approved=False,physical_device_approved=False,production_approved=False)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for key in ('run','jobs','artifacts','archive','output'):
        p.add_argument('--'+key,type=Path,required=True)
    a=p.parse_args()
    result=verify(a.archive,metadata(*(json.loads(p.read_text()) for p in (a.run,a.jobs,a.artifacts))))
    with a.output.open('x',encoding='utf-8') as f:
        json.dump(result,f,indent=2,sort_keys=True);f.write('\n')
    print(result['status'])


if __name__=='__main__':main()
