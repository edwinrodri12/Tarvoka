#!/usr/bin/env python3
"""Authenticate actual source.tar and original audio in a native QA ZIP, without extraction.
This is source and receipt evidence, not native PCM playback or release approval.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import tarfile
import zipfile

PREFIX = 'joint-audio-evidence/'
PCM = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'
MASTER_BLOB = '372a1bd6ffa0274f5c124f9094ff075e30e78826'
MUSIC = 'assets/audio/music/'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_hash(kind, data):
    return hashlib.sha1(f'{kind} {len(data)}\0'.encode() + data).hexdigest()


def tree_hash(files):
    """Rebuild Git tree ordering and mode bytes from regular file blobs."""
    nodes = {'': {}}
    for path, (mode, blob) in files.items():
        parts = path.split('/')
        parent = ''
        for part in parts[:-1]:
            child = parent + '/' + part if parent else part
            entry = ('40000', child)
            require(nodes[parent].get(part, entry) == entry, 'file/directory collision')
            nodes[parent][part] = entry
            nodes.setdefault(child, {})
            parent = child
        require(parts[-1] not in nodes[parent], 'duplicate tree entry')
        nodes[parent][parts[-1]] = (mode, blob)
    def encode(parent):
        rows = nodes[parent]
        data = bytearray()
        for name, (mode, obj) in sorted(rows.items(), key=lambda item: (item[0] + ('/' if item[1][0] == '40000' else '')).encode('utf-8')):
            sha = encode(obj) if mode == '40000' else obj
            data.extend(mode.encode() + b' ' + name.encode('utf-8') + b'\0' + bytes.fromhex(sha))
        return git_hash('tree', bytes(data))
    return encode('')


def inspect_source(stream, source, expected_tree):
    files, music, tracked, reference, seen = {}, {}, None, None, set()
    total = 0
    with tarfile.open(fileobj=stream, mode='r|') as tar:
        for member in tar:
            name = member.name
            p = PurePosixPath(name)
            require(not p.is_absolute() and '..' not in p.parts and str(p) == name and name not in seen, 'unsafe or duplicate tar path')
            seen.add(name)
            if member.isdir():
                continue
            require(member.isfile() and 0 <= member.size <= 128 * 1024**2, 'unsupported source member: ' + name)
            total += member.size
            require(total <= 1024**3 and len(files) < 20000, 'source size limit')
            data = tar.extractfile(member).read()
            require(len(data) == member.size, 'truncated source member')
            mode = '100755' if member.mode & 0o111 else '100644'
            files[name] = (mode, git_hash('blob', data))
            if name.startswith(MUSIC) and name.endswith('.ogg'):
                music[name] = {'sha256': digest(data), 'bytes': len(data)}
            elif name == 'docs/OST43_MASTERS.sha256':
                tracked = data
            elif name == 'docs/sfx_pcm_v32_reference.json':
                reference = json.loads(data)
        require(tar.pax_headers.get('comment') == source, 'wrong git archive commit')
    actual_tree = tree_hash(files)
    require(actual_tree == expected_tree, 'source Git tree mismatch')
    require(tracked is not None and git_hash('blob', tracked) == MASTER_BLOB, 'master checksum blob mismatch')
    masters = {}
    for line in tracked.decode().splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  (assets/audio/music/[a-z0-9_]+\.ogg)', line)
        require(match is not None, 'invalid original master row')
        sha, name = match.groups()
        require(name not in masters, 'duplicate original master')
        masters[name] = sha
    require(len(masters) == 43 and masters == {n: v['sha256'] for n, v in music.items()}, 'original audio bytes mismatch')
    require(reference is not None and reference['identity_sha256'] == PCM, 'source PCM reference mismatch')
    return files, music, reference, actual_tree


def replay(path, expected_sha, source, expected_tree):
    with path.open('rb') as stream:
        require(hashlib.file_digest(stream, 'sha256').hexdigest() == expected_sha, 'external archive digest mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) and sum(i.file_size for i in z.infolist()) <= 2*1024**3, 'invalid ZIP inventory')
        read = lambda name: z.read(PREFIX + name)
        require(read('source_commit.txt').decode().splitlines() == [source], 'wrong source receipt')
        hashes = {}
        for line in read('SHA256SUMS').decode().splitlines():
            match = re.fullmatch(r'([0-9a-f]{64})  \./([a-zA-Z0-9_.-]+)', line)
            require(match is not None, 'invalid evidence checksum row')
            sha, name = match.groups()
            require(name not in hashes and name != 'SHA256SUMS', 'duplicate evidence checksum row')
            with z.open(PREFIX + name) as stream:
                require(hashlib.file_digest(stream, 'sha256').hexdigest() == sha, 'evidence mismatch: ' + name)
            hashes[name] = sha
        require({PREFIX + n for n in hashes} | {PREFIX + 'SHA256SUMS'} == {n for n in names if n.startswith(PREFIX)}, 'unhashed evidence member')
        with z.open(PREFIX + 'source.tar') as stream:
            files, music, reference, actual_tree = inspect_source(stream, source, expected_tree)
        masters = json.loads(read('masters.json'))
        tracks = masters['tracks']
        require(len(tracks) == masters['count'] == 43 and len({t['id'] for t in tracks}) == 43, 'master receipt inventory mismatch')
        require({MUSIC + t['id'] + '.ogg': {k:t[k] for k in ('sha256','bytes')} for t in tracks} == music, 'master receipt does not match source bytes')
        require(masters['bytes'] == sum(t['bytes'] for t in tracks), 'master receipt size mismatch')
        bank = json.loads(read('sfx-manifest.json'))
        rows = {n:{k:v[k] for k in ('bytes','pcm_sha256')} for n,v in bank['cues'].items()}
        identity = digest(json.dumps(rows,sort_keys=True,separators=(',',':')).encode())
        loops = sorted(n for n,v in bank['cues'].items() if v['loop'] is True)
        require(len(rows) == bank['count'] == 67 and len(loops) == bank['loops'] == 18 and loops == sorted(reference['loop_cues']), 'PCM inventory mismatch')
        require(sum(v['bytes'] for v in rows.values()) == bank['pcm_bytes'] == 3352912 and identity == PCM, 'PCM receipt identity mismatch')
        proof = json.loads(read('sfx-reference-receipt.json'))
        require(proof['reference_comparison'] is True and proof['identity_sha256'] == PCM and proof['count'] == 67 and proof['loops'] == 18 and proof['pcm_bytes'] == 3352912, 'PCM reference receipt mismatch')
        return {'source':source,'tree':actual_tree,'archive_sha256':expected_sha,'source_files':len(files),'verified_evidence_files':len(hashes),'original_ogg_files':len(music),'original_ogg_bytes':masters['bytes'],'pcm_receipt_identity':identity,'scope':'source bytes and PCM receipts only; no playback or release approval'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    for key in ('sha256','source','tree'):
        parser.add_argument('--'+key,required=True)
    args = parser.parse_args()
    print(json.dumps(replay(args.archive,args.sha256,args.source,args.tree),indent=2,sort_keys=True))
