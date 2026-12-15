#!/usr/bin/env python3
"""Restore the exact OST43 bundle from the completed transport checkout.

No network, no fixture generation, no game checkout mutation. Only a new
output directory is allowed. The transport must match the original index.
"""
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

INDEX_BLOB = 'f71d2fbd87abd61e74f8af99d825c071531c5f85'
BUNDLE_SHA256 = '0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6'
BUNDLE_BYTES = 77827172
ROOT = 'd979258d9f74382c45f425967230e8751dfae4bd'
MASTER_LIST = '372a1bd6ffa0274f5c124f9094ff075e30e78826'
REF = 'refs/heads/ost43-masters'


def need(ok, message):
    if not ok:
        raise ValueError(message)


def git_blob(data):
    return hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()


def git(*args):
    return subprocess.check_output(['git', *map(str, args)], text=True).strip()


def recover(transport, destination):
    transport = Path(transport).resolve(strict=True)
    destination = Path(destination).absolute()
    need(not destination.exists() and not destination.is_symlink(), 'Destination already exists')
    need(destination.parent.is_dir(), 'Destination parent must exist')
    folder = transport / 'ost43_transfer'
    index = folder / 'index.json'
    need(folder.is_dir() and not folder.is_symlink() and index.is_file() and not index.is_symlink(), 'Missing exact transport index')
    raw = index.read_bytes()
    need(git_blob(raw) == INDEX_BLOB, 'Original transport index differs')
    meta = json.loads(raw)
    rows = meta['chunks']
    need(len(rows) == 51 and meta['bundle_sha256'] == BUNDLE_SHA256 and meta['bundle_bytes'] == BUNDLE_BYTES, 'Unexpected bundle metadata')
    expected = {f'part-{i:03}.bin' for i in range(51)}
    need({p.name for p in folder.glob('*.bin')} == expected, 'Incomplete or extra transport fragments')
    with tempfile.TemporaryDirectory(prefix='.ost43-restore-', dir=destination.parent) as tmp:
        work = Path(tmp)
        bundle = work / 'ost43-masters.bundle'
        digest = hashlib.sha256()
        total = 0
        with bundle.open('xb') as stream:
            for i, row in enumerate(rows):
                name = f'part-{i:03}.bin'
                need(row['index'] == i and row['path'] == 'ost43_transfer/' + name, 'Fragment order differs')
                part = folder / name
                need(part.is_file() and not part.is_symlink() and part.stat().st_size == row['bytes'], 'Invalid fragment: ' + name)
                data = part.read_bytes()
                need(hashlib.sha256(data).hexdigest() == row['sha256'] and git_blob(data) == row['sha'], 'Fragment digest differs: ' + name)
                stream.write(data)
                digest.update(data)
                total += len(data)
        need(total == BUNDLE_BYTES and digest.hexdigest() == BUNDLE_SHA256, 'Reconstructed bundle differs')
        need(git('bundle', 'list-heads', bundle) == ROOT + ' ' + REF, 'Unexpected bundle ref')
        checkout = work / 'originals'
        git('clone', '--quiet', '--branch', 'ost43-masters', bundle, checkout)
        need(git('-C', checkout, 'rev-parse', 'HEAD') == ROOT, 'Unexpected original root')
        entries = git('-C', checkout, 'ls-tree', '-r', 'HEAD').splitlines()
        paths = []
        for entry in entries:
            header, path = entry.split('\t', 1)
            mode, kind, _ = header.split()
            need(mode == '100644' and kind == 'blob' and '..' not in Path(path).parts and path.startswith(('assets/audio/music/', 'tools/music/ost43_sources/')), 'Unexpected bundle object: ' + path)
            paths.append(path)
        need(len(paths) == 138 and len(set(paths)) == 138 and sum(path.endswith('.ogg') for path in paths) == 43, 'Unexpected original inventory')
        music = checkout / 'assets/audio/music'
        manifest = json.loads((music / 'soundtrack_manifest.json').read_bytes())
        tracks = manifest['tracks']
        names = {t['id'] for t in tracks}
        need(len(tracks) == len(names) == 43 and names == {p.stem for p in music.glob('*.ogg')}, 'Unexpected master inventory')
        listing = ''.join(t['sha256'] + '  assets/audio/music/' + t['id'] + '.ogg\n' for t in tracks).encode()
        need(git_blob(listing) == MASTER_LIST, 'Master checksum list differs from candidate')
        for t in tracks:
            data = (music / (t['id'] + '.ogg')).read_bytes()
            need(len(data) == t['bytes'] and hashlib.sha256(data).hexdigest() == t['sha256'], 'Master digest differs: ' + t['id'])
        # Destination appears only after all original objects have passed.
        # No detached .git metadata or 77 MB transport is copied into the game.
        destination.mkdir()
        try:
            shutil.copytree(checkout / 'assets', destination / 'assets')
            shutil.copytree(checkout / 'tools', destination / 'tools')
            receipt = {'bundle_sha256': BUNDLE_SHA256, 'bundle_bytes': total,
                       'original_commit': ROOT, 'files': len(paths), 'tracks': len(tracks),
                       'master_list_blob': MASTER_LIST, 'transport_verified': True,
                       'native_audio_verified': False}
            (destination / 'recovery.json').write_text(json.dumps(receipt, indent=2) + '\n')
        except BaseException:
            shutil.rmtree(destination)
            raise
    print('PASS exact OST43 recovery: 51 fragments, 138 originals, 43 masters')
    return receipt


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('Usage: recover_ost43_transport.py TRANSPORT_CHECKOUT NEW_DESTINATION')
    try:
        recover(*sys.argv[1:])
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as exc:
        sys.exit('FAIL OST43 recovery: ' + str(exc))
