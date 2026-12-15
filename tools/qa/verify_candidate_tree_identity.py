#!/usr/bin/env python3
"""Compare exact immutable Git source trees; never certify runtime or release."""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

HEX = re.compile(r'[0-9a-f]{40}')


def git(repo, *args):
    return subprocess.check_output(['git', '-C', str(repo), *args], timeout=60)


def commit_tree(repo, commit):
    if not HEX.fullmatch(commit):
        raise ValueError('Expected full lowercase SHA-1 commit, not a branch or tag')
    if git(repo, 'cat-file', '-t', commit).strip() != b'commit':
        raise ValueError('Object is not a commit')
    resolved = git(repo, 'rev-parse', commit+'^{commit}').decode().strip()
    tree = git(repo, 'rev-parse', commit+'^{tree}').decode().strip()
    if resolved != commit or not HEX.fullmatch(tree):
        raise ValueError('Unresolved immutable identity')
    return tree


def audit(repo, evidence_commit, target_commit):
    a, b = (commit_tree(repo, c) for c in (evidence_commit, target_commit))
    raw = git(repo, 'diff', '--no-ext-diff', '--no-textconv', '--no-renames',
              '--name-only', '-z', a, b, '--')
    if raw and not raw.endswith(b'\0'):
        raise ValueError('Malformed Git path inventory')
    paths = sorted(p.decode('utf-8', errors='surrogateescape') for p in raw.split(b'\0')[:-1])
    if (a == b) != (not paths) or len(set(paths)) != len(paths):
        raise ValueError('Inconsistent Git tree diff')
    return {'schema': 1, 'status': 'IDENTICAL_TREE_ONLY' if a == b else 'REVALIDATION_REQUIRED',
            'evidence_commit': evidence_commit, 'evidence_tree': a,
            'target_commit': target_commit, 'target_tree': b,
            'changed_path_count': len(paths), 'changed_paths': paths,
            'runtime_approved': False, 'visual_approved': False,
            'physical_device_approved': False, 'production_approved': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, default=Path('.'))
    parser.add_argument('--evidence-commit', required=True)
    parser.add_argument('--target-commit', required=True)
    args = parser.parse_args()
    try:
        result = audit(args.repo, args.evidence_commit, args.target_commit)
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        print(json.dumps({'status':'INVALID_IDENTITY', 'error':str(exc),
                          'production_approved':False}), file=sys.stderr)
        return 2
    print(json.dumps(result, sort_keys=True, indent=2))
    return 0 if result['status'] == 'IDENTICAL_TREE_ONLY' else 1


if __name__ == '__main__':
    sys.exit(main())
