#!/usr/bin/env python3
"""Real-transport recovery and rejection checks, never native Godot evidence."""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from recover_ost43_transport import BUNDLE_SHA256, ROOT, recover


def check(transport):
    transport = transport.resolve(strict=True)
    source = transport / 'ost43_transfer'
    script = Path(__file__).with_name('recover_ost43_transport.py')
    with tempfile.TemporaryDirectory(prefix='ost43-recovery-tests-') as temp:
        root = Path(temp)
        out = root / 'restored'
        receipt = recover(transport, out)
        assert receipt['bundle_sha256'] == BUNDLE_SHA256
        assert receipt['original_commit'] == ROOT
        assert receipt['files'] == 138 and receipt['tracks'] == 43
        assert receipt['native_audio_verified'] is False
        assert len(list((out / 'assets/audio/music').glob('*.ogg'))) == 43
        assert not (out / '.git').exists()
        folder = root / 'fixture' / 'ost43_transfer'
        folder.mkdir(parents=True)
        # Copy input files to keep the original checkout immutable.
        for path in source.iterdir():
            if path.name == 'index.json' or path.suffix == '.bin':
                (folder / path.name).write_bytes(path.read_bytes())
        cases = []

        def reject(name, diagnostic, destination=None):
            target = destination or root / ('reject-' + name)
            result = subprocess.run([sys.executable, str(script), str(folder.parent), str(target)], capture_output=True, text=True)
            assert result.returncode != 0 and diagnostic in result.stderr, (name, result.returncode, result.stderr)
            if destination is None:
                assert not target.exists(), name
            cases.append(name)

        missing = folder / 'part-050.bin'
        raw = missing.read_bytes()
        missing.unlink()
        reject('missing', 'Incomplete or extra')
        missing.write_bytes(raw)
        extra = folder / 'extra.bin'
        extra.write_bytes(b'0')
        reject('extra', 'Incomplete or extra')
        extra.unlink()
        changed = folder / 'part-000.bin'
        raw = changed.read_bytes()
        changed.write_bytes(bytes([raw[0] ^ 1]) + raw[1:])
        reject('changed', 'Fragment digest differs')
        changed.write_bytes(raw)
        index = folder / 'index.json'
        raw = index.read_bytes()
        index.write_bytes(raw + b' ')
        reject('index', 'Original transport index differs')
        index.write_bytes(raw)
        part = folder / 'part-001.bin'
        part.unlink()
        part.symlink_to(source / part.name)
        reject('symlink', 'Invalid fragment')
        part.unlink()
        part.write_bytes((source / part.name).read_bytes())
        existing = root / 'existing'
        existing.mkdir()
        sentinel = existing / 'preserve'
        sentinel.write_bytes(b'untouched')
        reject('existing', 'Destination already exists', existing)
        assert sentinel.read_bytes() == b'untouched'
        print(json.dumps({'restored_exact': True, 'rejected': cases, 'native_audio_verified': False}, sort_keys=True))
        assert len(cases) == 6


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('transport', type=Path)
    check(parser.parse_args().transport)
