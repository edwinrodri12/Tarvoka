#!/usr/bin/env python3
"""Bind original/matched/current EGL archives to the exact strict schema-6 auditor.

Only a temporary projection gets the variant's canonical APK filename and digest;
original archives are unchanged. No ADB, new rendering, or signature attestation.
"""
import argparse
from contextlib import ExitStack, contextmanager
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import tempfile
from zipfile import BadZipFile, ZipFile

APK = 'TARVOKA-playable-emulator-qa.apk'
DEX = 'classes2.dex'
SIGNATURES = {'META-INF/ANDROIDD.SF', 'META-INF/ANDROIDD.RSA', 'META-INF/MANIFEST.MF'}
COMMON = ('source_commit.txt', 'main-source.sha256', 'apk.sha256', 'battle-reference.json', 'battle-reference.sha256')
MATCHED = ('apks.sha256', 'class-splice.json', 'variant-comparison.json')
AUDITOR = 'tools/qa/audit_android_active_battle.py'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def digest(stream):
    return hashlib.file_digest(stream, 'sha256').hexdigest()


def strict_json(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, 'Duplicate JSON key: '+key)
            result[key] = value
        return result
    def constant(value):
        raise ValueError('Invalid JSON constant: '+value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=constant)


def safe_name(name):
    p = PurePosixPath(name)
    return bool(name and p.parts and not p.is_absolute() and p.as_posix() == name and '..' not in p.parts
                and '\\' not in name and not any(ord(c) < 32 for c in name))


@contextmanager
def verified_zip(path, expected):
    require(re.fullmatch('[0-9a-f]{64}', expected), 'Expected full archive SHA-256')
    with Path(path).open('rb') as stream:
        require(digest(stream) == expected, 'Archive SHA-256 mismatch: '+str(path))
        stream.seek(0)
        with ZipFile(stream) as archive:
            entries = archive.infolist()
            require(len(entries) == len({e.filename for e in entries}), 'Duplicate ZIP member')
            require(all(safe_name(e.filename) and not e.is_dir() and
                        stat.S_IFMT(e.external_attr >> 16) in (0, stat.S_IFREG) for e in entries), 'Unsafe ZIP member')
            require(sum(e.file_size for e in entries) <= 2*1024**3, 'Oversized ZIP inventory')
            require(archive.testzip() is None, 'ZIP CRC failure')
            yield archive
        stream.seek(0)
        require(digest(stream) == expected, 'Archive changed during verification')


def read(z, name, limit=16*1024**2):
    entry = z.getinfo(name)
    require(0 <= entry.file_size <= limit, 'Oversized archive member: '+name)
    return z.read(entry)


def apk_hashes(raw):
    with ZipFile(io.BytesIO(raw)) as apk:
        entries = apk.infolist()
        require(len(entries) == len({e.filename for e in entries}), 'Duplicate APK member')
        require(all(safe_name(e.filename) for e in entries), 'Unsafe APK member')
        require(sum(e.file_size for e in entries) <= 1024**3, 'Oversized APK contents')
        require(SIGNATURES | {DEX, 'AndroidManifest.xml', 'assets/project.binary',
                              'lib/x86_64/libgodot_android.so'} <= set(apk.namelist()), 'Required APK entries missing')
        result = {}
        for entry in entries:
            with apk.open(entry) as stream:
                result[entry.filename] = digest(stream)  # reads all bytes, verifies CRC
        return result


def prepare(original, matched, runtime, target, checkout, variant):
    """Check raw archive relationships and stage the strict auditor's input layout."""
    require(variant in ('control','patched') and re.fullmatch('[0-9a-f]{40}', checkout), 'Invalid experiment identity')
    require(read(runtime,'variant.txt').decode().strip() == variant and read(runtime,'exit-code.txt').decode().strip() == '0',
            'Wrong variant or failed trial')
    for name in COMMON:
        require(read(original,name) == read(matched,name) == read(runtime,name), 'Original receipt mismatch: '+name)
    for name in MATCHED:
        require(read(matched,name) == read(runtime,name), 'Matched receipt mismatch: '+name)
    require(read(original,'source_commit.txt').decode().strip() == checkout, 'Checkout mismatch')
    original_raw = read(original,APK,1024**3)
    original_sha = sha(original_raw)
    require(read(original,'apk.sha256').decode().split() == [original_sha, APK], 'Original APK digest mismatch')
    ref = read(original,'battle-reference.json')
    require(read(original,'battle-reference.sha256').decode().split() == [sha(ref),'battle-reference.json'], 'Reference digest mismatch')
    require(isinstance(strict_json(ref),dict), 'Invalid reference object')
    comparison = strict_json(read(matched,'variant-comparison.json'))
    splice = strict_json(read(matched,'class-splice.json'))
    for receipt in (comparison,splice):
        require(isinstance(receipt,dict) and receipt.get('status') == 'PASS' and receipt.get('historical_sha256') == original_sha and
                receipt.get('target_dex') == DEX and receipt.get('unchanged_other_dex') == 3, 'Invalid matched build receipt')
    original_members = apk_hashes(original_raw)
    require(splice['historical_target_sha256'] == original_members[DEX], 'Original DEX digest mismatch')
    hashes, members = {}, {}
    for mode in ('control','patched'):
        raw = read(matched,mode+'.apk',1024**3)
        hashes[mode] = sha(raw)
        members[mode] = apk_hashes(raw)
        require(hashes[mode] == comparison[mode+'_sha256'] and members[mode][DEX] == splice[mode+'_target_sha256'], 'Variant digest mismatch: '+mode)
        require(members[mode].keys() == original_members.keys(), 'Variant APK inventory mismatch')
        changed = {n for n in original_members if original_members[n] != members[mode][n]}
        require(changed <= SIGNATURES | {DEX}, 'Unexpected original-to-variant member change')
        if mode == variant:
            selected = raw
    changes = {n for n in members['control'] if members['control'][n] != members['patched'][n]}
    require(DEX in changes and changes <= SIGNATURES | {DEX}, 'Unexpected matched member changes')
    other = {n for n in original_members if re.fullmatch(r'classes\d*\.dex',n)} - {DEX}
    require(len(other) == 3, 'Unexpected other DEX inventory')
    require(read(matched,'apks.sha256').decode().split() == [hashes['control'],'control.apk',hashes['patched'],'patched.apk'], 'Matched APK checksum mismatch')
    receipt = strict_json(read(runtime,'android/active-battle-receipt.json'))
    require(isinstance(receipt,dict) and type(receipt.get('schema')) is int and receipt['schema'] == 6 and receipt.get('status') == 'PASS'
            and receipt.get('physical_phone') is False and receipt.get('apk_sha256') == hashes[variant], 'Invalid current runtime receipt')
    apk, active = target/'apk', target/'active'
    apk.mkdir(); active.mkdir(); (active/'android').mkdir()
    # Project ONLY the validated variant hash into the canonical auditor layout.
    # The original apk.sha256 is preserved outside this temporary projection.
    for root in (apk,active):
        for name in COMMON:
            data = (hashes[variant]+'  '+APK+'\n').encode() if name == 'apk.sha256' else read(original,name)
            (root/name).write_bytes(data)
    (apk/APK).write_bytes(selected)
    for name in runtime.namelist():
        if name.startswith('android/'):
            rel = name.removeprefix('android/')
            require(safe_name(rel) and '/' not in rel, 'Unexpected runtime archive path: '+name)
            (active/'android'/rel).write_bytes(read(runtime,name,32*1024**2))
    return dict(checkout=checkout, variant=variant, original_apk_sha256=original_sha, variant_sha256=hashes[variant],
                reference_sha256=sha(ref), original_members=len(original_members), matched_changes=sorted(changes))


def verify_source(root, checkout, manifest):
    root = Path(root).resolve()
    def git(*args):
        return subprocess.check_output(['git','-C',str(root),*args],text=True).strip()
    require(git('rev-parse','HEAD') == checkout and not git('status','--porcelain','--untracked-files=all'), 'Wrong or dirty source checkout')
    names = set()
    for line in manifest.decode('utf-8').splitlines():
        m = re.fullmatch(r'([0-9a-f]{64})  (.+)',line)
        require(m is not None and safe_name(m[2]) and m[2] not in names, 'Invalid source manifest entry')
        names.add(m[2]); path = root/m[2]
        require(path.is_file() and path.resolve() == path, 'Missing or unsafe source file: '+m[2])
        with path.open('rb') as stream:
            require(digest(stream) == m[1], 'Source hash mismatch: '+m[2])
    require(AUDITOR in names, 'Strict auditor not bound to source manifest')
    return root, len(names)


def audit(original_path, matched_path, runtime_path, digests, checkout, variant, source_root, network_mode):
    require(network_mode in ('normal','offline'), 'Unknown network mode')
    with ExitStack() as stack:
        original, matched, runtime = [stack.enter_context(verified_zip(p,h)) for p,h in zip((original_path,matched_path,runtime_path),digests,strict=True)]
        target = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix='tarvoka-current-egl-')))
        report = prepare(original,matched,runtime,target,checkout,variant)
        root,count = verify_source(source_root,checkout,read(original,'main-source.sha256'))
        # Run the exact existing strict native archive auditor, not a weaker clone.
        result = subprocess.run([sys.executable,'-B',str(root/AUDITOR),checkout,str(target/'apk'),str(target/'active'),
                                 '--network-mode',network_mode,'--require-terminal'],cwd=root,
                                capture_output=True,check=True,timeout=120,env={**os.environ,'PYTHONDONTWRITEBYTECODE':'1'})
        strict = strict_json(result.stdout)
        require(isinstance(strict,dict) and strict.get('status') == 'PASS' and strict.get('checkout') == checkout and
                strict.get('apk_sha256') == report['variant_sha256'] and strict.get('reference_sha256') == report['reference_sha256'] and
                strict.get('network',{}).get('mode') == network_mode, 'Strict auditor output identity mismatch')
        verify_source(root,checkout,read(original,'main-source.sha256'))
        return dict(status='PASS',source_manifest_entries=count,**report,strict_audit=strict,
                    scope='Original and matched APK archive binding plus exact strict archived runtime audit; not causal, signing or hardware certification')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('original',type=Path); p.add_argument('matched',type=Path); p.add_argument('runtime',type=Path)
    p.add_argument('--sha256',nargs=3,required=True); p.add_argument('--checkout',required=True)
    p.add_argument('--variant',choices=('control','patched'),required=True); p.add_argument('--source-root',type=Path,required=True)
    p.add_argument('--network-mode',choices=('normal','offline'),required=True)
    args = p.parse_args()
    try:
        print(json.dumps(audit(args.original,args.matched,args.runtime,args.sha256,args.checkout,args.variant,args.source_root,args.network_mode),indent=2))
    except (ValueError,TypeError,KeyError,OSError,BadZipFile,RuntimeError,subprocess.SubprocessError) as exc:
        if isinstance(exc,subprocess.CalledProcessError) and exc.stderr:
            print(exc.stderr.decode(errors='replace'),file=sys.stderr)
        p.exit(1,'Current EGL archive audit failed: '+str(exc)+'\n')


if __name__ == '__main__':
    main()
