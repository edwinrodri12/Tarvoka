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
from audit_sfx_pack import PREFIX, inventory, verify_pcm_reference, apk_resources, reject_private_audio
from verify_sfx_native_pcm import audit as audit_native_pcm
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


# Generated Godot import sidecars and baked SFX are checked separately.
# The immutable original inputs and routing code must match the pinned tree.
PINNED_AUDIO_PATHS = (
    'assets/audio/music', 'scripts/audio', 'scripts/ui/Main.gd',
    'docs/OST43_MASTERS.sha256', 'docs/sfx_pcm_v32_reference.json',
    'tools/music/verify_ost43.py', 'tools/music/verify_ost43_apk.py',
    'tools/music/verify_ost43_release_delivery.py', 'tools/audit_sfx_pack.py',
    'tools/verify_sfx_native_pcm.py',
)


def verify_pinned_audio_sources(repo, source, tree):
    repo = repo.resolve()
    need(all(re.fullmatch(r'[0-9a-f]{40}',v) for v in (source,tree)), 'Invalid source pin')
    def git(*args):
        return subprocess.check_output(['git','-C',str(repo),*args])
    for rev,pin in [('HEAD',source),('HEAD^{tree}',tree)]:
        need(git('rev-parse',rev).decode().strip()==pin,'Source pin mismatch: '+rev)
    entries = {}
    for record in git('ls-tree','-r','-z',source,'--',*PINNED_AUDIO_PATHS).split(b'\0'):
        if not record:
            continue
        meta, raw_name = record.split(b'\t',1)
        mode, kind, oid = meta.decode('ascii').split()
        name = raw_name.decode('utf-8')
        need(kind=='blob' and mode in ('100644','100755') and name not in entries,
             'Invalid pinned audio entry: '+name)
        entries[name] = oid
    for prefix in PINNED_AUDIO_PATHS:
        need(any(p==prefix or p.startswith(prefix+'/') for p in entries),
             'Missing pinned audio source: '+prefix)
    for name, oid in entries.items():
        p = repo/name
        need(p.is_file() and p.resolve()==p, 'Missing or linked pinned audio source: '+name)
        raw = p.read_bytes()
        blob = hashlib.sha1(b'blob '+str(len(raw)).encode('ascii')+b'\0'+raw).hexdigest()
        need(blob==oid, 'Pinned audio source modified: '+name)
    return len(entries)


def archive_names(archive):
    names = archive.namelist()
    need(len(names)==len(set(names)), 'Duplicate archive entry')
    for name in names:
        parts = (name[:-1] if name.endswith('/') else name).split('/')
        need(chr(92) not in name and not any(p in ('','.','..') for p in parts),
             'Noncanonical archive entry: '+name)
    return names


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
        a, b = archive_names(bundle), archive_names(universal)
        reject_private_audio(a+b)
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
            # Original compressed inputs must be delivered via native Godot imports,
            # not accidentally shipped a second time as raw soundtrack assets.
            need(not ('/assets/assets/audio/music/' in '/'+path and
                      path.lower().endswith(('.ogg','.wav','.mid','.midi','.flac','.mp3'))),
                 'Raw soundtrack source packaged: '+path)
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
                if path != PREFIX+'manifest.json':
                    need(raw[:4] in (b'RSRC', b'RSCC'), 'Delivered audio resource is not native: '+path)
    return {'audio_entries':len(wanted),'original_tracks':43,'native_music_bytes':sum(r['bytes'] for r in music.values()),'sfx_cues':67,'audio_delivery_identical':True}


def audit(repo, aab, apk, source, tree):
    pinned_count = verify_pinned_audio_sources(repo, source, tree)
    original = verify(repo)
    music = verify_apk(repo,apk,original)
    folder = repo/PREFIX
    files, manifest = inventory(folder)
    ref = json.loads((repo/'docs/sfx_pcm_v32_reference.json').read_text(encoding='utf-8'))
    pcm = verify_pcm_reference(manifest,ref)
    need(manifest['count']==67 and manifest['loops']==18 and manifest['pcm_bytes']==3352912,'Unexpected V32 PCM inventory')
    apk_resources(apk,files)
    native_pcm = audit_native_pcm(apk,ref)
    need(native_pcm['pcm_identity_sha256']==pcm, 'Direct native PCM mismatch')
    result = compare_delivery(aab,apk,music,files,(folder/'manifest.json').read_bytes())
    result.update(source_commit=source,source_tree=tree,pinned_audio_source_files=pinned_count,aab_sha256=file_sha(aab),apk_sha256=file_sha(apk),sfx_pcm_identity_sha256=pcm,sfx_pcm_bytes=manifest['pcm_bytes'],direct_native_pcm_verified=True,scope='Exact original/native audio delivery only; not signing, SDK, runtime or artistic approval')
    return result


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ('repo','aab','apk'):
        p.add_argument(arg,type=Path)
    p.add_argument('--source',required=True);p.add_argument('--tree',required=True);p.add_argument('--receipt',required=True,type=Path)
    a=p.parse_args()
    need(not a.receipt.exists() and not a.receipt.is_symlink(), 'Receipt must be a new file')
    result=audit(a.repo.resolve(),a.aab,a.apk,a.source,a.tree)
    with a.receipt.open('x',encoding='utf-8') as out:
        out.write(json.dumps(result,indent=2)+'\n')
    print('PASS OST43 release audio delivery: 43 originals, 67 V32 cues, 154 identical audio entries')
