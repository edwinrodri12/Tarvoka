"""Download an exact GitHub Actions archive; never publish partial or wrong bytes."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time


class ArchiveError(RuntimeError):
    pass


def download(repo, artifact, expected, target, *, runner=subprocess.run, pause=time.sleep):
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repo):
        raise ArchiveError('invalid repository')
    if not re.fullmatch(r'[1-9][0-9]*', artifact) or not re.fullmatch(r'[a-f0-9]{64}', expected):
        raise ArchiveError('invalid artifact identity')
    target = Path(target)
    endpoint = f'repos/{repo}/actions/artifacts/{artifact}/zip'
    for attempt in range(1, 5):
        partial = None
        try:
            with tempfile.NamedTemporaryFile(dir=target.parent, prefix=target.name+'.', suffix='.part', delete=False) as stream:
                partial = Path(stream.name)
                print(f'Downloading artifact {artifact} (attempt {attempt}/4)', flush=True)
                try:
                    result = runner(['gh', 'api', '--method', 'GET', endpoint], stdout=stream, timeout=90, check=False)
                    success = result.returncode == 0
                except subprocess.TimeoutExpired:
                    success = False
            if success:
                with partial.open('rb') as stream:
                    checksum = hashlib.sha256()
                    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
                        checksum.update(chunk)
                    actual = checksum.hexdigest()
                if actual != expected:
                    raise ArchiveError('archive SHA256 mismatch')
                os.replace(partial, target)
                return
        finally:
            if partial is not None:
                partial.unlink(missing_ok=True)
        if attempt < 4:
            pause(5 * attempt)
    raise ArchiveError(f'artifact {artifact} unavailable after four attempts')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('repo')
    parser.add_argument('artifact')
    parser.add_argument('sha256')
    parser.add_argument('target', type=Path)
    args = parser.parse_args()
    try:
        download(args.repo, args.artifact, args.sha256, args.target)
    except (ArchiveError, OSError) as error:
        parser.exit(1, f'{error}\n')


if __name__ == '__main__':
    main()
