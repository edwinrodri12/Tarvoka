#!/usr/bin/env python3
"""Install the exact TARVOKA OST43 masters into the audio candidate branch.
Dry-run by default; --commit stages, verifies and commits; --publish also pushes.
No force push, main writes, credential handling, or asset overwrites.
"""
import argparse
import hashlib
import re
import subprocess
import sys
from pathlib import Path

BRANCH = 'audio/ost43-v2-joint-candidate-20261215'
ROOT = 'd979258d9f74382c45f425967230e8751dfae4bd'
DIGEST = '0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6'
BUNDLE_REF = 'refs/heads/ost43-masters'
ALLOWED_ORIGINS = {'https://github.com/edwinrodri12/Tarvoka', 'https://github.com/edwinrodri12/Tarvoka.git', 'git@github.com:edwinrodri12/Tarvoka.git', 'ssh://git@github.com/edwinrodri12/Tarvoka.git'}


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha256(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for part in iter(lambda: f.read(1024 * 1024), b''):
            h.update(part)
    return h.hexdigest()


def install(repo, bundle, commit=False, publish=False):
    repo = repo.resolve()
    bundle = bundle.resolve(strict=True)
    def git(*args, raw=False):
        data = subprocess.check_output(['git', '-C', str(repo), *args])
        return data if raw else data.decode('utf-8').strip()
    need(Path(git('rev-parse', '--show-toplevel')).resolve() == repo, 'Use the repository root')
    need(git('branch', '--show-current') == BRANCH, 'Checkout the isolated audio candidate branch, never main')
    need(not git('status', '--porcelain', '--untracked-files=all'), 'Worktree/index must be clean; preserve existing changes')
    need(sha256(bundle) == DIGEST, 'Exact bundle SHA-256 mismatch')
    need((repo / 'tools/music/verify_ost43.py').is_file() and (repo / 'docs/OST43_MASTERS.sha256').is_file(), 'Missing repository verifier or master checksums')
    if publish:
        need(git('remote', 'get-url', 'origin') in ALLOWED_ORIGINS, 'Unexpected origin URL')
        git('fetch', '--no-tags', 'origin', BRANCH)
        remote = git('rev-parse', 'FETCH_HEAD')
        need(git('rev-parse', 'HEAD') == remote, 'Candidate has changed or contains unpublished commits; reconcile first')
    git('bundle', 'verify', str(bundle))
    refs = git('bundle', 'list-heads', str(bundle)).splitlines()
    need(refs == [ROOT + ' ' + BUNDLE_REF], 'Unexpected bundle root or refs')
    git('fetch', '--no-tags', str(bundle), BUNDLE_REF)
    need(git('rev-parse', 'FETCH_HEAD') == ROOT, 'Fetched root differs')
    incoming = {}
    for entry in git('ls-tree', '-r', '-z', ROOT, raw=True).split(b'\0'):
        if not entry:
            continue
        meta, name = entry.decode('utf-8').split('\t', 1)
        mode, kind, oid = meta.split()
        need(kind == 'blob' and mode == '100644' and re.fullmatch(r'[a-zA-Z0-9_./-]+', name) and '..' not in name.split('/'), 'Unexpected bundle object: ' + name)
        need(name.startswith(('assets/audio/music/', 'tools/music/ost43_sources/')), 'Unexpected bundle path: ' + name)
        need(name not in incoming, 'Duplicate bundle path: ' + name)
        incoming[name] = oid
    need(len(incoming) == 138 and sum(n.endswith('.ogg') for n in incoming) == 43, 'Unexpected bundle inventory')
    existing = {}
    for entry in git('ls-files', '--stage', '-z', raw=True).split(b'\0'):
        if not entry:
            continue
        meta, name = entry.decode('utf-8').split('\t', 1)
        mode, oid, stage = meta.split()
        need(stage == '0', 'Unmerged index')
        existing[name] = (mode, oid)
    conflicts = [n for n, oid in incoming.items() if (n in existing and existing[n] != ('100644', oid)) or (n not in existing and (repo/n).exists())]
    need(not conflicts, 'Would overwrite existing assets: ' + ', '.join(conflicts))
    new = sorted(set(incoming) - set(existing))
    print(f'Exact bundle verified: 43 OGG, {len(incoming)} files, {len(new)} new paths. No conflicts.')
    if not (commit or publish):
        print('Dry run only. Use --commit or --publish after reviewing.')
        return
    if new:
        git('restore', '--source=' + ROOT, '--staged', '--worktree', '--', *new)
    # Verify all actual original OGGs before making a commit.
    subprocess.run([sys.executable, str(repo/'tools/music/verify_ost43.py'), str(repo)], check=True)
    staged = set(git('diff', '--cached', '--name-only').splitlines())
    need(staged == set(new), 'Unexpected staged paths; inspect index before continuing')
    if staged:
        git('commit', '-m', 'Install exact OST43 masters and original composition sources')
    print('Verified master commit:', git('rev-parse', 'HEAD'))
    if publish:
        # Explicit single branch refspec; normal non-forced push rejects races.
        git('push', 'origin', 'HEAD:refs/heads/' + BRANCH)
        print('Published only to ' + BRANCH)
    print('Native master and Android package checks are still required.')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('bundle', type=Path)
    p.add_argument('--repo', type=Path, default=Path('.'))
    mode = p.add_mutually_exclusive_group()
    mode.add_argument('--commit', action='store_true')
    mode.add_argument('--publish', action='store_true')
    a = p.parse_args()
    try:
        install(a.repo, a.bundle, a.commit, a.publish)
    except (ValueError, OSError, subprocess.CalledProcessError) as e:
        print('STOP:', e, file=sys.stderr)
        print('No force push attempted. If verification failed after staging, inspect the index; do not reset user changes.', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
