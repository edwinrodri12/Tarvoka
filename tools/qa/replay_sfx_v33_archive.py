#!/usr/bin/env python3
"""Replay the private V33 native A/B archive against an exact Git source.
Digital evidence only: never an acoustic, physical Android or release approval.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

SOURCE = 'c49d7be4420798329bf25c580b6f095848f5444b'
TREE = '79a56e9608c177bb613e86702d12fd0d8055c000'
PCM = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'
CUES = 'boat_light drone_rotor engine_tracked engine_wheeled jet_heavy jet_light rotor_heavy rotor_light ship_heavy submarine mixed'.split()
RAW = {f'{mode}_{cue}.f32le' for cue in CUES for mode in ('v32', 'v33')}
SOURCE_PATHS = [f'scripts/audio/{s}.gd' for s in ('SfxBankV1','SfxMixerV1','SfxPlayerV1','SfxProfilesV1','SfxLoopCenterCandidateV33')]
SOURCE_PATHS += [f'tests/test_candidate_sfx_loop_{s}_v33.gd' for s in ('center','mix_ab')]
SOURCE_PATHS += ['tools/bake_sfx_bank.gd'] + [f'tools/{s}.py' for s in ('audit_sfx_loop_center','audit_sfx_loop_mix_ab','audit_sfx_loop_channels','test_audit_sfx_loop_center','test_audit_sfx_loop_mix_ab','test_audit_sfx_loop_channels')]
SOURCE_PATHS += ['qa/sfx-mechanical-loop-centering.json','docs/sfx_pcm_v32_reference.json']
ROOT_FILES = set('source-commit.txt source-tree.txt source.sha256 python-tests.log engine-zip.sha256 engine-version.txt import.log bake.log baked-v32.json parity.log native-ab.log independent-ab.json replay.log source-recheck.log summary.txt'.split())
NATIVE_FILES = RAW | {'ab.json','SHA256SUMS'}
DIAGNOSTIC = re.compile(r'SCRIPT ERROR:|(^|\s)ERROR:|Parse Error:|ObjectDB instances leaked|resources still in use|Leaked instance:')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def digest_stream(stream):
    h = hashlib.sha256()
    for block in iter(lambda: stream.read(1024*1024), b''):
        h.update(block)
    return h.hexdigest()


def parse_hashes(raw, expected):
    result = {}
    for line in raw.decode('utf-8').splitlines():
        m = re.fullmatch(r'([0-9a-f]{64})  ([A-Za-z0-9_./-]+)', line)
        require(m is not None, 'invalid hash row')
        value, name = m.groups()
        require(name in expected and name not in result, 'unexpected or duplicate hash path: '+name)
        result[name] = value
    require(set(result) == set(expected), 'incomplete hash inventory')
    return result


def unique_json(raw):
    def pairs(items):
        result = {}
        for key, val in items:
            require(key not in result, 'duplicate JSON key: '+key)
            result[key] = val
        return result
    def bad(value):
        raise ValueError('nonfinite JSON: '+value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=bad)


def read_source(repo):
    def git(*args):
        return subprocess.check_output(['git','-C',str(repo),*args])
    require(git('rev-parse', SOURCE+'^{tree}').decode().strip()==TREE, 'wrong source tree')
    return {name:git('show', SOURCE+':'+name) for name in SOURCE_PATHS}


def admit(z, trusted):
    infos = z.infolist()
    names = [i.filename for i in infos]
    require(len(names)==len(set(names)), 'duplicate ZIP member')
    require(set(names)==ROOT_FILES | {'native-ab/'+name for name in NATIVE_FILES}, 'archive inventory differs')
    require(sum(i.file_size for i in infos)<=256*1024**2, 'archive too large')
    require(all(not i.is_dir() and 0<i.file_size<=16*1024**2 for i in infos), 'invalid member size')
    require(z.read('source-commit.txt').decode().splitlines()==[SOURCE], 'source commit mismatch')
    require(z.read('source-tree.txt').decode().splitlines()==[TREE], 'source tree mismatch')
    require(z.read('summary.txt').decode().splitlines()==['python=success','prepare=success','parity=success','native_ab=success'], 'native job not successful')
    require(z.read('engine-version.txt').decode().splitlines()==['4.3.stable.official.77dcf97d8'], 'wrong engine')
    require(set(trusted)==set(SOURCE_PATHS), 'trusted source inventory differs')
    expected = parse_hashes(z.read('source.sha256'), SOURCE_PATHS)
    require(all(sha(trusted[name])==value for name,value in expected.items()), 'source content differs from pinned Git objects')
    require(z.read('source-recheck.log').decode().splitlines()==[name+': OK' for name in expected], 'source recheck incomplete')
    for name, marker in {'bake.log':'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes', 'parity.log':'DC candidate: 67 cues, 18 loops, 10 centered, 57 unchanged; failures=0', 'native-ab.log':'Mechanical A/B: 22 native Master windows; failures=0', 'replay.log':'PASS_CHANNEL_AND_INPUT_INTEGRITY_ONLY'}.items():
        require(marker in z.read(name).decode().splitlines(), 'missing marker: '+name)
    for name in ('import.log','bake.log','parity.log','native-ab.log'):
        require(not any(DIAGNOSTIC.search(line) for line in z.read(name).decode().splitlines()), 'native diagnostic: '+name)
    test_log=z.read('python-tests.log').decode().splitlines()
    require(any(re.fullmatch(r'Ran 13 tests in .+', line) for line in test_log) and 'OK' in test_log, 'Python preflight missing')
    bank=unique_json(z.read('baked-v32.json'))
    rows={name:{k:v[k] for k in ('bytes','pcm_sha256')} for name,v in bank['cues'].items()}
    require(len(rows)==67 and bank['loops']==18 and sum(v['bytes'] for v in rows.values())==bank['pcm_bytes']==3352912, 'baked bank inventory differs')
    require(sha(json.dumps(rows,sort_keys=True,separators=(',',':')).encode())==PCM, 'baked bank identity differs')
    hashes=parse_hashes(z.read('native-ab/SHA256SUMS'), RAW | {'ab.json'})
    for name,value in hashes.items():
        with z.open('native-ab/'+name) as stream:
            require(digest_stream(stream)==value, 'raw capture digest mismatch: '+name)
    return rows, hashes


def same_report(a,b):
    if type(a) is not type(b):
        return False
    if isinstance(a,dict):
        return a.keys()==b.keys() and all(same_report(v,b[k]) for k,v in a.items())
    if isinstance(a,list):
        return len(a)==len(b) and all(same_report(x,y) for x,y in zip(a,b))
    if isinstance(a,float):
        return math.isfinite(a) and math.isfinite(b) and math.isclose(a,b,rel_tol=1e-10,abs_tol=1e-12)
    return a==b


def replay(archive, expected_sha, repo):
    with archive.open('rb') as stream:
        require(digest_stream(stream)==expected_sha, 'external archive digest mismatch')
    trusted=read_source(repo)
    with zipfile.ZipFile(archive) as z, tempfile.TemporaryDirectory(prefix='v33-replay-') as tmp:
        rows,hashes=admit(z,trusted)
        root=Path(tmp)
        for name,raw in trusted.items():
            if name.startswith('tools/audit_sfx_loop_') or name=='qa/sfx-mechanical-loop-centering.json':
                target=root/name
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(raw)
        captures=root/'captures'
        captures.mkdir()
        for name in NATIVE_FILES:
            (captures/name).write_bytes(z.read('native-ab/'+name))
        report=root/'recomputed.json'
        subprocess.run([sys.executable,'-E','-s',str(root/'tools/audit_sfx_loop_mix_ab.py'),'native',str(captures),str(report),'--require-channel-proof','--reference',str(root/'qa/sfx-mechanical-loop-centering.json')],check=True,cwd=root,timeout=180)
        actual=unique_json(report.read_bytes())
        archived=unique_json(z.read('independent-ab.json'))
        require(same_report(actual,archived), 'independent A/B report differs from recomputation')
        proof=actual['channel_proof']
        require(actual['schema']==2 and actual['release_approved'] is False and proof['single_pairs']==10 and len(proof['windows'])==22, 'invalid replay scope')
        for row in proof['windows'][-2:]:
            for cue in ('rain','rifle','explosion_heavy'):
                require(row['inputs'][cue]==rows[cue], 'mixed input is not original V32: '+cue)
        return {'source':SOURCE,'tree':TREE,'archive_sha256':expected_sha,'native_windows_replayed':22,'verified_capture_hashes':len(hashes),'single_pairs':10,'release_approved':False,'scope':'private native digital capture replay only'}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    parser.add_argument('--sha256',required=True)
    parser.add_argument('--repo',required=True,type=Path,help='Git repository containing the exact source commit')
    args=parser.parse_args()
    print(json.dumps(replay(args.archive,args.sha256,args.repo),indent=2,sort_keys=True))
