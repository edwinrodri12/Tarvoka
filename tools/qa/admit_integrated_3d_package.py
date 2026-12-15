#!/usr/bin/env python3
"""Pair authenticated build and desktop calibration artifacts, not device proof."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile

MASTER_BLOB = '372a1bd6ffa0274f5c124f9094ff075e30e78826'
PCM = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'
CAPTURES = set('active_home active_battle_initial active_battle_first active_command active_resumed active_cold_home active_cold_battle active_battle_third pending_baseline pending_selected_a pending_prepared_a pending_cancelled_a pending_native_back_a pending_committed_a pending_cold_battle pending_committed_b'.split())
A03 = {f'scripts/ui/{stem}{suffix}' for stem in ('A03LoiteringArtV1','A03BattleActionsV1','UnitModels3D','BattleTerrain3D','Battle3DMapView') for suffix in ('.gdc','.gd.remap')}
PREFIX = 'assets/generated/sfx_pcm_v32/'


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def digest_file(path):
    digest = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024*1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def json_file(path):
    def pairs(items):
        out = {}
        for key, value in items:
            need(key not in out, 'Duplicate JSON key: '+key)
            out[key] = value
        return out
    def bad(value):
        raise ValueError('Nonfinite JSON: '+value)
    result = json.loads(path.read_bytes(), object_pairs_hook=pairs, parse_constant=bad)
    need(type(result) is dict, 'Expected JSON object: '+path.name)
    return result


def original_hashes(path):
    raw = path.read_bytes()
    need(hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()==MASTER_BLOB, 'Wrong original master inventory')
    result = {}
    for line in raw.decode().splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  assets/audio/music/([a-z0-9_]+)\.ogg', line)
        need(match is not None and match[2] not in result, 'Malformed master inventory')
        result[match[2]]=match[1]
    need(len(result)==43, 'Wrong original master count')
    return result


def admit(apk, receipts, native, masters, commit, tree):
    apk, receipts, native, masters = map(Path,(apk,receipts,native,masters))
    need(all(re.fullmatch('[0-9a-f]{40}', x) for x in (commit,tree)), 'Expected exact Git identities')
    source = json_file(receipts/'TARVOKA-debug.source.json')
    need(source=={'source_commit':commit,'source_tree':tree}, 'Wrong Android source/tree')
    identity = json_file(receipts/'TARVOKA-debug.identity.json')
    need(identity.get('schema')==2 and identity.get('source_commit')==commit and identity.get('package')=='com.edwinrodri12.tarvoka' and identity.get('abis')==['arm64-v8a'] and identity.get('launcher_verified_pngs')==12 and identity.get('physical_android_validation') is False, 'Wrong APK identity')
    need(apk.stat().st_size==identity.get('apk_bytes') and digest_file(apk)==identity.get('apk_sha256'), 'APK bytes differ')
    cal = json_file(native/'desktop-calibration-receipt.json')
    need(cal.get('schema')==1 and cal.get('source_commit')==commit and cal.get('source_tree')==tree and cal.get('desktop_only') is True and cal.get('physical_device_approved') is False and cal.get('production_approved') is False, 'Wrong desktop calibration identity')
    expected = {'battle-reference.json','pending-reference.json','reference-layout.json'} | {'desktop-3d-calibration/'+name+'.png' for name in CAPTURES}
    need(type(cal.get('sha256')) is dict and set(cal['sha256'])==expected, 'Incomplete calibration inventory')
    for name, digest in cal['sha256'].items():
        need(digest_file(native/name)==digest, 'Calibration bytes differ: '+name)
    music = json_file(receipts/'TARVOKA-debug.ost43.json')
    original = json_file(receipts/'TARVOKA-debug.ost43-source.json')
    rows = original_hashes(masters)
    tracks = music.get('tracks',[])
    need(music.get('count')==43 and music.get('bytes')==78513394 and len(tracks)==43 and {t['id']:t['sha256'] for t in tracks}==rows, 'Wrong OST43 masters')
    need({k:v for k,v in music.items() if k!='apk_resources'}==original, 'Original/package music receipts differ')
    resources = music.get('apk_resources',{})
    need(set(resources)==set(rows), 'Incomplete imported soundtrack')
    sfx = json_file(receipts/'TARVOKA-debug.sfx.json')
    need(sfx.get('count')==67 and sfx.get('loops')==18 and sfx.get('pcm_bytes')==3352912 and sfx.get('reference_comparison') is True and sfx.get('pcm_identity_sha256')==PCM and len(sfx.get('resources',{}))==67, 'Wrong SFX PCM identity')
    a03 = json_file(receipts/'TARVOKA-debug.a03.json')
    need(a03.get('status')=='a03_package_pass' and a03.get('android_runtime_tested') is False and a03.get('artistic_approval') is False and set(a03.get('compiled_resources',{}))==A03, 'Incomplete A03 package receipt')
    with ZipFile(apk) as z:
        names = z.namelist()
        need(len(names)==len(set(names)), 'Duplicate APK paths')
        def check_member(member, row):
            info = z.getinfo(member)
            need(type(row.get('bytes')) is int and 0<info.file_size==row['bytes']<=16*1024*1024 and sha(z.read(info))==row.get('sha256'), 'Packaged bytes differ: '+member)
        seen = set()
        for track, row in resources.items():
            member = row['member']
            need(re.fullmatch(r'assets/\.godot/imported/'+re.escape(track)+r'\.ogg-[0-9a-f]{32}\.oggvorbisstr',member) is not None and member not in seen,'Invalid music mapping')
            check_member(member,row)
            seen.add(member)
        actual={n for n in names if any(n.startswith('assets/.godot/imported/'+track+'.ogg-') for track in rows) and n.endswith('.oggvorbisstr')}
        need(actual==seen,'Wrong packed music inventory')
        actual_sfx={n for n in names if n.startswith('assets/'+PREFIX) and n.endswith('.res')}
        need(actual_sfx=={'assets/'+n for n in sfx['resources']},'Wrong packed SFX inventory')
        for member,row in sfx['resources'].items():
            need(re.fullmatch(re.escape(PREFIX)+r'[a-z0-9_]+\.res',member) is not None,'Invalid SFX mapping')
            check_member('assets/'+member,row)
        for member,row in a03['compiled_resources'].items():
            check_member('assets/'+member,row)
    return {'schema':1,'status':'ADMITTED_COMBINED_PACKAGE_AND_DESKTOP_ONLY','source_commit':commit,'source_tree':tree,'apk_sha256':identity['apk_sha256'],'music_resources':43,'sfx_resources':67,'a03_resources':len(A03),'calibration_sha256':digest_file(native/'desktop-calibration-receipt.json'),'android_runtime_approved':False,'physical_device_approved':False,'production_approved':False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('apk','receipts','native','masters','output'):
        p.add_argument('--'+name,type=Path,required=True)
    p.add_argument('--source-commit',required=True); p.add_argument('--source-tree',required=True)
    a=p.parse_args()
    a.output.unlink(missing_ok=True)
    try:
        result=admit(a.apk,a.receipts,a.native,a.masters,a.source_commit,a.source_tree)
        a.output.write_text(json.dumps(result,indent=2)+'\n')
    except (OSError,ValueError,KeyError,TypeError) as error:
        p.exit(1,'FAIL combined package admission: '+str(error)+'\n')
    print(result['status'])

if __name__=='__main__':
    main()
