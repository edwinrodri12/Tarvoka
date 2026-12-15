#!/usr/bin/env python3
"""Preserve exact unpublished Web package before browser QA, not a release receipt."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import tempfile

REQUIRED = {'index.html', 'index.js', 'index.wasm', 'index.pck', 'studio-version.json'}
CHECKERS = {'check_m06_studio.cjs', 'check_a08_shared_webgl.cjs', 'naval_pause_audio.cjs', 'studio_sfx_web_probe.cjs', 'studio_sfx_web_worklet.cjs', 'm06_webgl_gate.sh'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    require(path.is_file() and not path.is_symlink(), 'nonregular file: '+str(path))
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024*1024), b''):
            h.update(block)
    return h.hexdigest()


def json_read(path):
    def pairs(items):
        out = {}
        for k, v in items:
            require(k not in out, 'duplicate JSON key: '+k)
            out[k] = v
        return out
    def bad(value):
        raise ValueError('nonfinite JSON: '+value)
    require(path.is_file() and not path.is_symlink(), 'missing JSON: '+str(path))
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=pairs, parse_constant=bad)


def source_identity(web, source, bundle):
    require(re.fullmatch('[a-f0-9]{40}', source) and re.fullmatch('[a-f0-9]{64}', bundle), 'invalid expected identity')
    manifest = json_read(web/'studio-version.json')
    require(manifest.get('source_commit') == source and manifest.get('bundle_sha256') == bundle, 'served manifest identity differs')
    require(sha(web/'index.pck') == bundle, 'actual PCK differs')
    require(manifest.get('m06_entry') == '?unidad=m06' and isinstance(manifest.get('m06_revision'), str) and bool(manifest['m06_revision']), 'missing M06 entry')
    for key in ('m06_source_sha256', 'm06_combat_source_sha256'):
        require(isinstance(manifest.get(key), str) and re.fullmatch('[a-f0-9]{64}', manifest[key]), 'missing exact '+key)
    return manifest


def web_inventory(web):
    files = {p.name for p in web.iterdir() if p.name.startswith('index.') or p.name == 'studio-version.json'}
    require(REQUIRED <= files, 'incomplete Godot root package')
    require(all(re.fullmatch(r'index\.[a-zA-Z0-9_.-]+', n) or n == 'studio-version.json' for n in files), 'unsafe package filename')
    return {n: sha(web/n) for n in sorted(files)}


def checker_inventory(checkers):
    return {n: sha(checkers/n) for n in sorted(CHECKERS)}


def verify(root, source, bundle):
    require(root.is_dir() and not root.is_symlink(), 'invalid archive root')
    require({p.name for p in root.iterdir()} == {'web', 'checker', 'receipt.json'}, 'archive root inventory differs')
    web, checkers = root/'web', root/'checker'
    require(all(p.is_dir() and not p.is_symlink() for p in (web, checkers)), 'invalid archive directory')
    require({p.name for p in checkers.iterdir()} == CHECKERS, 'checker inventory differs')
    actual_web = web_inventory(web)
    require({p.name for p in web.iterdir()} == set(actual_web), 'unexpected archived web entry')
    source_identity(web, source, bundle)
    expected = {'schema': 1, 'status': 'UNTESTED_DIAGNOSTIC_PACKAGE', 'source_commit': source, 'bundle_sha256': bundle,
                'published': False, 'release_approved': False, 'web': actual_web, 'checker': checker_inventory(checkers)}
    receipt = json_read(root/'receipt.json')
    require(type(receipt.get('schema')) is int and receipt == expected, 'archive receipt differs')
    return expected


def capture(web, checkers, root, source, bundle):
    require(not root.exists() and not root.is_symlink(), 'archive destination already exists')
    source_identity(web, source, bundle)
    web_hashes = web_inventory(web)
    checker_hashes = checker_inventory(checkers)
    root.parent.mkdir(parents=True, exist_ok=True)
    # Stage on the same filesystem and verify before making it visible.
    with tempfile.TemporaryDirectory(prefix='.sfx-archive-', dir=root.parent) as temp:
        staged = Path(temp)/'package'
        for name, src, hashes in [('web', web, web_hashes), ('checker', checkers, checker_hashes)]:
            dst = staged/name
            dst.mkdir(parents=True)
            for file in hashes:
                shutil.copyfile(src/file, dst/file)
        receipt = {'schema': 1, 'status': 'UNTESTED_DIAGNOSTIC_PACKAGE', 'source_commit': source, 'bundle_sha256': bundle,
                   'published': False, 'release_approved': False, 'web': web_hashes, 'checker': checker_hashes}
        (staged/'receipt.json').write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n', encoding='utf-8')
        verify(staged, source, bundle)
        require(web_inventory(web) == web_hashes and checker_inventory(checkers) == checker_hashes, 'source changed during capture')
        require(not root.exists() and not root.is_symlink(), 'archive destination appeared')
        os.rename(staged, root)
    return verify(root, source, bundle)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='mode', required=True)
    c = sub.add_parser('capture'); c.add_argument('web', type=Path); c.add_argument('checkers', type=Path); c.add_argument('root', type=Path)
    v = sub.add_parser('verify'); v.add_argument('root', type=Path)
    for p in (c, v):
        p.add_argument('--source', required=True); p.add_argument('--bundle', required=True)
    args = parser.parse_args()
    result = capture(args.web, args.checkers, args.root, args.source, args.bundle) if args.mode == 'capture' else verify(args.root, args.source, args.bundle)
    print(result['status'] + ': ' + str(len(result['web'])) + ' exact Web files, ' + str(len(result['checker'])) + ' exact checkers')


if __name__ == '__main__':
    main()
