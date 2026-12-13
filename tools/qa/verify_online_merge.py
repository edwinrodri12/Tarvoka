"""Read-only Git integration gate for two pinned commits (Git >=2.38)."""
import argparse
import json
from pathlib import Path
import re
import subprocess


class MergeGateError(RuntimeError):
    pass


def git(repo, *args, accepted=(0,)):
    result = subprocess.run(['git', '-C', str(repo), *args], capture_output=True,
                            timeout=90, check=False)
    if result.returncode not in accepted:
        raise MergeGateError(f'git {args[0]} failed ({result.returncode})')
    return result


def commit(repo, value):
    if not re.fullmatch(r'[0-9a-f]{40}', value):
        raise MergeGateError('exact SHA-1 commit required')
    result = git(repo, 'rev-parse', '--verify', value+'^{commit}').stdout.strip().decode('ascii')
    if result != value:
        raise MergeGateError('commit identity mismatch')
    return result


def entries(repo, tree):
    records = git(repo, 'ls-tree', '-r', '-z', tree).stdout.split(b'\0')
    result = {}
    for record in records:
        if not record:
            continue
        metadata, path = record.split(b'\t', 1)
        mode, kind, oid = metadata.split(b' ')
        result[path] = (mode, kind, oid)
    return result


def changed(before, after):
    return {p for p in before.keys() | after.keys() if before.get(p) != after.get(p)}


def names(paths):
    # JSON encoding safely represents names with unusual bytes/newlines.
    return [path.decode('utf-8', errors='backslashreplace') for path in sorted(paths)]


def verify(repo, main, candidate):
    main, candidate = commit(repo, main), commit(repo, candidate)
    bases = git(repo, 'merge-base', '--all', main, candidate, accepted=(0, 1)).stdout.splitlines()
    if len(bases) != 1:
        raise MergeGateError('exactly one common ancestor required')
    base = bases[0].decode('ascii')
    old, current, proposed = (entries(repo, sha) for sha in (base, main, candidate))
    main_changes, candidate_changes = changed(old, current), changed(old, proposed)
    overlap = main_changes & candidate_changes
    report = {'main':main, 'candidate':candidate, 'base':base,
              'main_paths':len(main_changes), 'candidate_paths':len(candidate_changes),
              'overlap':names(overlap), 'tree':None, 'conflicts':False,
              'unexpected_paths':[], 'passed':False}
    merged = git(repo, 'merge-tree', '--write-tree', main, candidate, accepted=(0, 1))
    if merged.returncode == 1:
        report['conflicts'] = True
        # Git output can contain arbitrary filenames/content. Keep JSON safe;
        # do not print merged conflict blobs or any source contents.
        return report
    tree = merged.stdout.splitlines()[0].decode('ascii')
    if not re.fullmatch(r'[0-9a-f]{40}', tree):
        raise MergeGateError('unexpected merge-tree result')
    report['tree'] = tree
    # Disjoint changes must be preserved byte-for-byte, including Git modes,
    # deletions, binary blobs, symlinks and gitlinks. Even a clean textual
    # merge with overlapping edits requires separate human/agent review.
    expected = dict(current)
    for path in candidate_changes:
        if path in proposed:
            expected[path] = proposed[path]
        else:
            expected.pop(path, None)
    actual = entries(repo, tree)
    unexpected = changed(expected, actual)
    report['unexpected_paths'] = names(unexpected)
    report['passed'] = not overlap and not unexpected
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo',type=Path,default=Path.cwd())
    parser.add_argument('--main',required=True)
    parser.add_argument('--candidate',required=True)
    args = parser.parse_args()
    try:
        report = verify(args.repo,args.main,args.candidate)
    except (MergeGateError, subprocess.TimeoutExpired, OSError) as exc:
        print(json.dumps({'passed':False,'error':str(exc)},ensure_ascii=True))
        return 2
    print(json.dumps(report,ensure_ascii=True,sort_keys=True))
    if report['passed']:
        print('PASS pinned Git integration: disjoint changes and exact merged tree')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
