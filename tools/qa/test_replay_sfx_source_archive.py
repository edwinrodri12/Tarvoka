#!/usr/bin/env python3
"""Synthetic archive admission regression; not a native audio certificate."""
import hashlib
import io
import json
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import replay_sfx_source_archive as audit


class SourceArchive(unittest.TestCase):
    def test_real_git_tree_modes_and_sort(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            subprocess.run(['git', 'init', '-q', str(root)], check=True)
            rows = {'a.c': b'code', 'a/z': b'z', 'a0': b'zero', 'accent/é': b'utf8', 'run.sh': b'#!/bin/sh\n'}
            for path, data in rows.items():
                item = root / path
                item.parent.mkdir(parents=True, exist_ok=True)
                item.write_bytes(data)
            (root / 'run.sh').chmod(0o755)
            subprocess.run(['git', '-C', tmp, 'add', '.'], check=True)
            actual = subprocess.check_output(['git', '-C', tmp, 'write-tree'], text=True).strip()
            files = {p: ('100755' if p == 'run.sh' else '100644', audit.git_hash('blob', v)) for p, v in rows.items()}
            self.assertEqual(audit.tree_hash(files), actual)
            files['run.sh'] = ('100644', files['run.sh'][1])
            self.assertNotEqual(audit.tree_hash(files), actual)

    def test_file_directory_collision(self):
        blob = ('100644', 'a' * 40)
        for rows in ({'a': blob, 'a/b': blob}, {'a/b': blob, 'a': blob}):
            with self.assertRaisesRegex(ValueError, 'collision|duplicate'):
                audit.tree_hash(rows)

    def fixture(self, change=None):
        source = 'a' * 40
        tracks = {f'{audit.MUSIC}cue{i:02}.ogg': f'fixture-{i}'.encode() for i in range(43)}
        master = ''.join(f'{audit.digest(data)}  {name}\n' for name, data in sorted(tracks.items())).encode()
        rows = {f'cue{i:02}': {'bytes': 2 if i else 3352912 - 132, 'pcm_sha256': audit.digest(str(i).encode())} for i in range(67)}
        pcm = audit.digest(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode())
        bank = {'count': 67, 'loops': 18, 'pcm_bytes': 3352912, 'cues': {n: dict(v, loop=i < 18) for i, (n, v) in enumerate(rows.items())}}
        ref = {'identity_sha256': pcm, 'loop_cues': list(rows)[:18]}
        data = dict(tracks, **{'docs/OST43_MASTERS.sha256': master, 'docs/sfx_pcm_v32_reference.json': json.dumps(ref).encode()})
        if change == 'music':
            data[next(iter(tracks))] = b'altered'
        tree = audit.tree_hash({n: ('100644', audit.git_hash('blob', v)) for n, v in data.items()})
        tar_bytes = io.BytesIO()
        with tarfile.open(fileobj=tar_bytes, mode='w', format=tarfile.PAX_FORMAT, pax_headers={'comment': source}) as tar:
            for name, value in data.items():
                entry = tarfile.TarInfo(name)
                entry.size = len(value)
                tar.addfile(entry, io.BytesIO(value))
            if change in ('duplicate_tar', 'unsafe_tar', 'symlink_tar'):
                entry = tarfile.TarInfo(next(iter(data)) if change == 'duplicate_tar' else ('../outside' if change == 'unsafe_tar' else 'link'))
                if change == 'symlink_tar':
                    entry.type = tarfile.SYMTYPE
                    entry.linkname = 'outside'
                tar.addfile(entry, io.BytesIO())
        master_receipt = {'count': 43, 'bytes': sum(map(len, tracks.values())), 'tracks': [{'id': Path(n).stem, 'bytes': len(v), 'sha256': audit.digest(v)} for n, v in tracks.items()]}
        proof = {'reference_comparison': True, 'identity_sha256': pcm, 'count': 67, 'loops': 18, 'pcm_bytes': 3352912}
        if change == 'receipt':
            master_receipt['tracks'][0]['sha256'] = 'b' * 64
        if change == 'pcm':
            bank['cues']['cue00']['pcm_sha256'] = 'b' * 64
        if change == 'proof':
            proof['reference_comparison'] = False
        files = {'source_commit.txt': (source + '\n').encode(), 'source.tar': tar_bytes.getvalue(), 'masters.json': json.dumps(master_receipt).encode(), 'sfx-manifest.json': json.dumps(bank).encode(), 'sfx-reference-receipt.json': json.dumps(proof).encode()}
        checks = ''.join(f'{audit.digest(data)}  ./{name}\n' for name, data in files.items()).encode()
        if change == 'inner_hash':
            files['masters.json'] += b' '
        if change == 'unhashed':
            files['unexpected.txt'] = b'not in manifest'
        files['SHA256SUMS'] = checks
        return source, tree, pcm, audit.git_hash('blob', master), files

    def run_fixture(self, change=None):
        source, tree, pcm, master_blob, files = self.fixture(change)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'fixture.zip'
            with zipfile.ZipFile(path, 'w') as z:
                for name, data in files.items():
                    z.writestr(audit.PREFIX + name, data)
            sha = hashlib.sha256(path.read_bytes()).hexdigest()
            with patch.multiple(audit, PCM=pcm, MASTER_BLOB=master_blob):
                return audit.replay(path, '0' * 64 if change == 'external' else sha, 'b' * 40 if change == 'source' else source, 'b' * 40 if change == 'tree' else tree)

    def test_valid_fixture(self):
        result = self.run_fixture()
        self.assertEqual(result['source_files'], 45)
        self.assertEqual(result['original_ogg_files'], 43)
        self.assertEqual(result['verified_evidence_files'], 5)

    def test_reject_mutations(self):
        cases = {'external': 'external archive', 'source': 'wrong source', 'tree': 'Git tree', 'music': 'original audio bytes', 'receipt': 'master receipt', 'pcm': 'PCM receipt', 'proof': 'PCM reference receipt', 'inner_hash': 'evidence mismatch', 'unhashed': 'unhashed evidence', 'duplicate_tar': 'unsafe or duplicate', 'unsafe_tar': 'unsafe or duplicate', 'symlink_tar': 'unsupported source member'}
        for change, message in cases.items():
            with self.subTest(change=change):
                with self.assertRaisesRegex(ValueError, message):
                    self.run_fixture(change)


if __name__ == '__main__':
    unittest.main()
