#!/usr/bin/env python3
"""Bind exact OST43/V32 package receipts to one actual APK and source tree."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import sys
import zipfile

from verify_ost43_apk import mapping
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from audit_sfx_pack import PREFIX, verify_pcm_reference, reject_private_audio


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    digest = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def track_index(rows):
    result = {row['id']: row for row in rows}
    need(len(rows) == len(result) == 43, 'Expected 43 unique originals')
    return result


def verify(repo, apk, folder, source, tree):
    need(all(re.fullmatch(r'[0-9a-f]{40}', v) for v in (source, tree)), 'Invalid source pin')
    def read(name):
        return json.loads((folder / ('TARVOKA-debug.' + name + '.json')).read_text(encoding='utf-8'))
    origin, identity, original, music, sfx = [read(k) for k in ('source', 'identity', 'ost43-source', 'ost43', 'sfx')]
    need(origin == {'source_commit': source, 'source_tree': tree}, 'Build source/tree mismatch')
    digest = file_sha(apk)
    need(identity['schema'] == 2 and identity['source_commit'] == source and identity['apk_sha256'] == digest and identity['apk_bytes'] == apk.stat().st_size, 'APK identity receipt mismatch')
    need(identity['abis'] == ['arm64-v8a'] and identity['physical_android_validation'] is False, 'Unexpected APK identity scope')
    need(original == {k: v for k, v in music.items() if k != 'apk_resources'}, 'Music source/package receipt mismatch')
    tracks = track_index(original['tracks'])
    manifest = track_index(json.loads((repo/'assets/audio/music/soundtrack_manifest.json').read_text(encoding='utf-8'))['tracks'])
    pins = {}
    for line in (repo/'docs/OST43_MASTERS.sha256').read_text(encoding='utf-8').splitlines():
        if not line:
            continue
        m = re.fullmatch(r'([0-9a-f]{64})  assets/audio/music/([a-z0-9_]+)\.ogg', line)
        need(m is not None and m[2] not in pins, 'Invalid original checksum list')
        pins[m[2]] = m[1]
    need(set(tracks) == set(manifest) == set(pins) == set(music['apk_resources']), 'Original/packaged music inventory mismatch')
    for name, row in tracks.items():
        t = manifest[name]
        need(row['sha256'] == t['sha256'] == pins[name] and row['bytes'] == t['bytes'] and row['channels'] == 2 and row['rate'] == 44100, 'Original music identity mismatch: '+name)
        need(math.isfinite(row['seconds']) and abs(row['seconds']-t['seconds']) < .08, 'Original music duration mismatch: '+name)
    need(original['count'] == 43 and original['bytes'] == sum(r['bytes'] for r in tracks.values()) and abs(original['duration']-sum(r['seconds'] for r in tracks.values())) < .001, 'Music receipt totals mismatch')
    reference = json.loads((repo/'docs/sfx_pcm_v32_reference.json').read_text(encoding='utf-8'))
    need(sfx['schema'] == 1 and sfx['package'] == apk.name and sfx['reference_comparison'] is True and sfx['count'] == reference['count'] == 67 and sfx['pcm_bytes'] == reference['pcm_bytes'] and sfx['pcm_identity_sha256'] == reference['identity_sha256'], 'SFX receipt identity mismatch')
    with zipfile.ZipFile(apk) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid APK ZIP')
        reject_private_audio(names)
        libs = {n.split('/')[1] for n in names if re.fullmatch(r'lib/[^/]+/[^/]+\.so', n)}
        need(libs == {'arm64-v8a'} and 'lib/arm64-v8a/libgodot_android.so' in names, 'APK ARM64 inventory mismatch')
        def resource(member, row, limit):
            need(member in names and type(row['bytes']) is int and 0 < row['bytes'] <= limit and z.getinfo(member).file_size == row['bytes'], 'APK resource size/inventory mismatch: '+member)
            raw = z.read(member)
            need(sha(raw) == row['sha256'], 'APK resource digest mismatch: '+member)
            need(raw[:4] in (b'RSRC', b'RSCC'), 'APK resource is not native: '+member)
        expected = set()
        sidecars = set()
        for name, row in music['apk_resources'].items():
            sidecar = 'assets/assets/audio/music/'+name+'.ogg.import'
            need(sidecar in names and 0 < z.getinfo(sidecar).file_size <= 65536, 'APK music sidecar missing: '+name)
            remap = 'assets/'+mapping(z.read(sidecar).decode('utf-8'), name)
            need(remap == row['member'] and remap not in expected, 'APK music remap/receipt mismatch: '+name)
            expected.add(remap); sidecars.add(sidecar)
            resource(remap, row, 16*1024*1024)
        need(sidecars == {n for n in names if n.startswith('assets/assets/audio/music/') and n.endswith('.ogg.import')}, 'Unexpected music sidecar inventory')
        need(expected == {n for n in names if n.startswith('assets/.godot/imported/') and n.endswith('.oggvorbisstr') and any(n.startswith('assets/.godot/imported/'+k+'.ogg-') for k in tracks)}, 'Unexpected music resource inventory')
        sfx_manifest_name = 'assets/'+PREFIX+'manifest.json'
        need(sfx_manifest_name in names and z.getinfo(sfx_manifest_name).file_size <= 1024*1024, 'Missing packaged SFX manifest')
        baked = json.loads(z.read(sfx_manifest_name))
        need(verify_pcm_reference(baked, reference) == sfx['pcm_identity_sha256'] and baked['loops'] == sfx['loops'], 'Packaged SFX PCM reference mismatch')
        wanted = {PREFIX+name+'.res' for name in baked['cues']}
        need(set(sfx['resources']) == wanted and {'assets/'+n for n in wanted} == {n for n in names if n.startswith('assets/'+PREFIX) and n.endswith('.res')}, 'SFX resource inventory mismatch')
        for name, row in sfx['resources'].items():
            resource('assets/'+name, row, 2*1024*1024)
    return {'schema': 1, 'source_commit': source, 'source_tree': tree, 'apk_sha256': digest, 'apk_bytes': apk.stat().st_size,
            'original_tracks': 43, 'native_music_bytes': sum(r['bytes'] for r in music['apk_resources'].values()),
            'sfx_cues': 67, 'sfx_pcm_identity_sha256': sfx['pcm_identity_sha256'], 'sfx_pcm_bytes': sfx['pcm_bytes'],
            'scope': 'Actual APK/receipt consistency; no signature verification, runtime or physical device approval'}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    for key in ('repo', 'apk', 'folder'):
        p.add_argument(key, type=Path)
    p.add_argument('--source', required=True); p.add_argument('--tree', required=True); p.add_argument('--receipt', required=True, type=Path)
    a = p.parse_args(); a.receipt.unlink(missing_ok=True)
    result = verify(a.repo, a.apk, a.folder, a.source, a.tree)
    a.receipt.write_text(json.dumps(result, indent=2)+'\n', encoding='utf-8')
    print('PASS OST43 Android bundle: exact APK/source, 43 original tracks and 67 V32 resources')
