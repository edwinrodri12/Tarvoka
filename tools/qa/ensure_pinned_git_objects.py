#!/usr/bin/env python3
"""Ensure immutable historical QA commits exist, without moving local refs.

The workflow's checkout is trusted, but independent historical branches
might not be fetched. Fetch only missing, exact commit IDs from the
expected origin using the ephemeral GitHub CLI credential helper.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess

ORIGIN = 'https://github.com/edwinrodri12/Tarvoka'
SHA = re.compile(r'[0-9a-f]{40}\Z')


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def normalize(url):
    return url.rstrip('/').removesuffix('.git').lower()


def ensure(repo, revisions, *, expected_origin=ORIGIN):
    revisions = list(revisions)
    require(0 < len(revisions) <= 16 and len(revisions) == len(set(revisions))
            and all(isinstance(s, str) and SHA.fullmatch(s) for s in revisions),
            'Expected unique full lowercase commit SHAs')
    repo = Path(repo).resolve(strict=True)
    env = dict(os.environ, GIT_TERMINAL_PROMPT='0', GCM_INTERACTIVE='Never')
    def git(*args, check=True):
        return subprocess.run(['git', '-C', str(repo), *args], env=env, check=check,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                              timeout=180)
    require(git('rev-parse', '--is-inside-work-tree').stdout.strip() == 'true', 'Not a Git worktree')
    urls = git('remote', 'get-url', '--all', 'origin').stdout.splitlines()
    require(len(urls) == 1 and normalize(urls[0]) == normalize(expected_origin), 'Unexpected origin URL')
    head = git('rev-parse', 'HEAD').stdout.strip()
    refs = git('for-each-ref', '--format=%(refname) %(objectname)').stdout
    result = {}
    for revision in revisions:
        obj = git('cat-file', '-t', revision, check=False)
        if obj.returncode != 0:
            # Reset inherited credential helpers. Do not write a token to the
            # checkout, command arguments, remote URL or a persisted config.
            git('-c', 'credential.helper=', '-c', 'credential.helper=!gh auth git-credential',
                '-c', 'credential.interactive=never', 'fetch', '--no-tags', '--no-recurse-submodules',
                '--no-write-fetch-head', 'origin', revision)
            result[revision] = 'fetched'
        else:
            result[revision] = 'present'
        require(git('cat-file', '-t', revision).stdout.strip() == 'commit'
                and git('rev-parse', '--verify', revision+'^{commit}').stdout.strip() == revision,
                'Pinned object is not the exact commit: '+revision)
    require(git('rev-parse', 'HEAD').stdout.strip() == head and
            git('for-each-ref', '--format=%(refname) %(objectname)').stdout == refs,
            'Unexpected reference change while fetching pinned commits')
    return result


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('revision', nargs='+')
    args = p.parse_args()
    try:
        print(json.dumps(ensure(Path.cwd(), args.revision), sort_keys=True))
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        # Avoid dumping subprocess stderr (credential/transport diagnostics).
        p.exit(1, 'Pinned dependency preflight failed: '+str(exc)+'\n')
