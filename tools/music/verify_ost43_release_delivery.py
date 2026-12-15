#!/usr/bin/env python3
"""Check exact OST43/V32 delivery from installTime AAB to universal APK."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from audit_sfx_pack import PREFIX, inventory, verify_pcm_reference, apk_resources
from verify_ost43 import verify, verify_apk
from verify_ost43_apk import mapping


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def file_sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024*1024), b''):
            h.update(block)
    return h.hexdigest()


def relevant(name):
    return (name.startswith('assets/audio/music/') and name.endswith('.ogg.import')
            or name.startswith('.godot/imported/') and name.endswith('.oggvorbisstr')
            or name.startswith(PREFIX) and (name.endswith('.res') or name == PREFIX+'manifest.json'))


def compare_delivery(aab, apk, music, sfx_files, sfx_manifest):
    need(len(music) == 43 and len(sfx_files) == 67, 'Wrong exact audio inventory')
    expected = {}
    remaps = {}
    for track, row in music.items():
        need(re.fullmatch(r'[a-z0-9_]+', track) is not None, 'Invalid original track ID')
        target = row['member'].removeprefix('assets/')
        need(row['member'] == 'assets/'+target and target not in expected, 'Invalid/duplicate original member')
        expected[target] = (row['bytes'], row['sha256'])
        remaps['assets/audio/music/'+track+'.ogg.import'] = (track, target)
    for path, raw in sfx_files.items():
        need(path.startswith(PREFIX) and path.endswith('.res') and path not in expected, 'Invalid SFX path')
        expected[path] = (len(raw), sha(raw))
    expected[PREFIX+'manifest.json'] = (len(sfx_manifest), sha(sfx_manifest))
    wanted = set(expected) | set(remaps)
    with zipfile.ZipFile(aab) as bundle, zipfile.ZipFile(apk) as universal:
        a, b = bundle.namelist(), universal.namelist()
        need(len(a) == len(set(a)) and len(b) == len(set(b)), 'Duplicate archive entry')
        actual_a, actual_b = set(), set()
        for path in a:
            parts = path.split('/',2)
            if len(parts)==3 and parts[1]=='assets' and relevant(parts[2]):
                need(parts[0]=='installTime', 'Audio outside installTime module: '+path)
                actual_a.add(parts[2])
        for path in b:
            if path.startswith('assets/') and relevant(path[7:]):
                actual_b.add(path[7:])
        need(actual_a == wanted and actual_b == wanted, 'Delivered audio inventory mismatch')
        # Editable sources must stay in the repository, not the release pack.
        for path in a+b:
            need('/assets/tools/music/' not in '/'+path, 'Editable music sources packaged: '+path)
        for path in wanted:
            aa, bb = 'installTime/assets/'+path, 'assets/'+path
            size = bundle.getinfo(aa).file_size
            need(size == universal.getinfo(bb).file_size and 0 < size <= 16*1024*1024, 'Delivered audio size mismatch: '+path)
            raw = bundle.read(aa)
            need(raw == universal.read(bb), 'AAB/APK audio bytes differ: '+path)
            if path in remaps:
                track, target = remaps[path]
                need(size <= 65536 and mapping(raw.decode('utf-8'),track) == target, 'Delivered remap differs: '+track)
            else:
                need((size,sha(raw)) == expected[path], 'Delivered resource differs from imported source: '+path)
    return {'audio_entries':len(wanted),'original_tracks':43,'native_music_bytes':sum(r['bytes'] for r in music.values()),'sfx_cues':67,'audio_delivery_identical':True}


def audit(repo, aab, apk, source, tree):
    need(all(re.fullmatch(r'[0-9a-f]{40}',v) for v in (source,tree)), 'Invalid source pin')
    for rev,pin in [('HEAD',source),('HEAD^{tree}',tree)]:
        need(subprocess.check_output(['git','-C',str(repo),'rev-parse',rev],text=True).strip()==pin,'Source pin mismatch: '+rev)
    original = verify(repo)
    music = verify_apk(repo,apk,original)
    folder = repo/PREFIX
    files, manifest = inventory(folder)
    ref = json.loads((repo/'docs/sfx_pcm_v32_reference.json').read_text(encoding='utf-8'))
    pcm = verify_pcm_reference(manifest,ref)
    need(manifest['count']==67 and manifest['loops']==18 and manifest['pcm_bytes']==3352912,'Unexpected V32 PCM inventory')
    apk_resources(apk,files)
    result = compare_delivery(aab,apk,music,files,(folder/'manifest.json').read_bytes())
    result.update(source_commit=source,source_tree=tree,aab_sha256=file_sha(aab),apk_sha256=file_sha(apk),sfx_pcm_identity_sha256=pcm,sfx_pcm_bytes=manifest['pcm_bytes'],scope='Exact original/native audio delivery only; not signing, SDK, runtime or artistic approval')
    return result


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ('repo','aab','apk'):
        p.add_argument(arg,type=Path)
    p.add_argument('--source',required=True);p.add_argument('--tree',required=True);p.add_argument('--receipt',required=True,type=Path)
    a=p.parse_args();a.receipt.unlink(missing_ok=True)
    result=audit(a.repo.resolve(),a.aab,a.apk,a.source,a.tree)
    a.receipt.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print('PASS OST43 release audio delivery: 43 originals, 67 V32 cues, 154 identical audio entries')
