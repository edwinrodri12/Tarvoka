#!/usr/bin/env python3
"""Recover an exact candidate Git checkout from its private Actions object pack.
Does not access the network, import signing secrets, or publish a branch.
"""
import argparse
import hashlib
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

BRANCH = 'audio/ost43-main-candidate-20261214'
FILES = {'commit.txt', 'tree.txt', 'shallow', 'checkout.pack', 'SHA256SUMS'}
OID = re.compile(r'[0-9a-f]{40}')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def restore(archive, target, commit, tree):
    need(OID.fullmatch(commit) and OID.fullmatch(tree), 'Expected full Git commit and tree SHA-1 from repository')
    target = target.resolve()
    need(not target.exists(), 'Target must not exist; no overwrite')
    with tempfile.TemporaryDirectory(prefix='ost43-kit-') as tmp:
        kit = Path(tmp)
        with zipfile.ZipFile(archive) as z:
            names = z.namelist()
            need(len(names) == len(FILES) and set(names) == FILES, 'Unexpected or duplicate kit entries')
            for name in names:
                info = z.getinfo(name)
                need(0 < info.file_size <= (250 * 1024 * 1024 if name == 'checkout.pack' else 4096), 'Invalid kit entry size')
                with z.open(info) as src, (kit / name).open('xb') as dst:
                    while chunk := src.read(1024 * 1024):
                        dst.write(chunk)
        hashes = {}
        for line in (kit/'SHA256SUMS').read_text().splitlines():
            m = re.fullmatch(r'([0-9a-f]{64})  ([a-zA-Z0-9.]+)', line)
            need(m is not None and m.group(2) in FILES - {'SHA256SUMS'} and m.group(2) not in hashes, 'Invalid checksum list')
            hashes[m.group(2)] = m.group(1)
        need(set(hashes) == FILES - {'SHA256SUMS'}, 'Incomplete checksum list')
        for name, digest in hashes.items():
            with (kit/name).open('rb') as f:
                actual = hashlib.file_digest(f, 'sha256').hexdigest()
            need(actual == digest, 'Checksum mismatch: '+name)
        need((kit/'commit.txt').read_text().strip() == commit, 'Candidate commit mismatch')
        need((kit/'tree.txt').read_text().strip() == tree, 'Candidate tree mismatch')
        need((kit/'shallow').read_text().splitlines() == [commit], 'Unexpected shallow boundary')
        target.mkdir(parents=True, exist_ok=False)
        def git(*args, stdin=None):
            return subprocess.check_output(['git','-C',str(target),*args], stdin=stdin, text=True).strip()
        git('init','-q','--initial-branch='+BRANCH)
        (target/'.git/shallow').write_text(commit+'\n')
        with (kit/'checkout.pack').open('rb') as f:
            git('index-pack','--stdin', stdin=f)
        need(git('rev-parse',commit+'^{tree}') == tree, 'Git object tree mismatch')
        git('update-ref','refs/heads/'+BRANCH,commit)
        git('reset','--hard',commit)
        need(git('rev-parse','HEAD') == commit and git('rev-parse','HEAD^{tree}') == tree,'Checkout identity mismatch')
        need(not git('status','--porcelain','--untracked-files=all'),'Checkout not clean')
        git('fsck','--no-reflogs')
    print('PASS exact offline checkout:', commit, tree, target)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('kit',type=Path)
    p.add_argument('target',type=Path)
    p.add_argument('--commit',required=True)
    p.add_argument('--tree',required=True)
    a=p.parse_args()
    try:
        restore(a.kit,a.target,a.commit,a.tree)
    except (ValueError,OSError,subprocess.CalledProcessError,zipfile.BadZipFile) as e:
        p.exit(1,'STOP offline checkout: '+str(e)+'\n')

if __name__=='__main__':
    main()
