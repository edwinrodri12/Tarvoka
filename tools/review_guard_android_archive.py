"""Replay a Guard Android CI artifact against its exact, trusted source checkout.

This verifies provenance and the original auditor contract, not a new emulator run.
An older receipt cannot certify a later source revision or stricter contract.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile

PKG = 'com.edwinrodri12.tarvoka.guardvisualqa'
APK = 'build/TARVOKA-guard-visual-qa.apk'
STATES = ('original','candidate','warm','restored','warm_again','arm','mixed_full','mixed_restored','final','terminal_attack','terminal_fallen','terminal_late','terminal_recovered')
MAP = ('original','active','restored','reactivated','final','peer','selected','selected_restored')
FRAMES = {f'f{i}_{s}.png' for i in range(8) for s in STATES} | {f'eight_{s}.png' for s in ('original','candidate','restored')} | {f'tactical/map_{s}.png' for s in MAP}
SOURCES = {'scripts/ui/'+s+'.gd' for s in ('UnitModels3D','InfantryFamilyV1','InfantrySculptFinishV2','BattleTerrain3D','Battle3DMapView','G11BattleContextV25','WinterBattleBiome','VisualStyle')} | {'scripts/core/UnitRoles.gd','tools/qa/guard_android_visual.sh','tools/review_guard_android_visual.py','tools/test_review_guard_android_visual.py','tools/test_guard_android_visual_host.py','tools/review_guard_android_tactical.py','tools/test_review_guard_android_tactical.py'}
GENERATED = {'qa_android_guard_visual/runner.gd','qa_android_guard_visual/runner.tscn'}
REQUIRED = {'source_commit.txt','source.sha256','generated.sha256','apk.sha256','guard-visual-qa.apk','badging.txt','signing.txt','entries.txt','device_sdk.txt','device_abis.txt','initial-packages.txt','install.txt','runtime-logcat.txt','collected.txt','missing.txt','collection-errors.txt','independent-audit.json','device-screen.png','runtime/receipt.json'} | {'runtime/'+n for n in FRAMES}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def file_sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def manifest(raw, expected):
    rows = {}
    for line in raw.splitlines():
        m = re.fullmatch(r'([0-9a-f]{64}) [ *](.+)', line)
        need(m is not None, 'invalid SHA manifest line')
        value, name = m.groups()
        need(name in expected and name not in rows, 'unexpected or duplicate SHA manifest path: '+name)
        rows[name] = value
    need(set(rows) == expected, 'incomplete SHA manifest')
    return rows


def unpack(archive, dest):
    seen, files, total = set(), set(), 0
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            name = info.filename.rstrip('/')
            p = PurePosixPath(name)
            need(name and not p.is_absolute() and str(p)==name and '\\' not in name and '..' not in p.parts and ':' not in name, 'unsafe archive path')
            need(name not in seen, 'duplicate archive member: '+name)
            seen.add(name)
            mode = stat.S_IFMT(info.external_attr >> 16)
            need(mode in (0, stat.S_IFREG, stat.S_IFDIR) and not (mode==stat.S_IFDIR and not info.is_dir()) and not (mode==stat.S_IFREG and info.is_dir()), 'nonregular archive entry')
            if info.is_dir():
                continue
            total += info.file_size
            need(len(seen)<=512 and total<=1024**3 and info.file_size<=512*1024**2, 'archive size budget')
            target = dest.joinpath(*p.parts)
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(info) as src, target.open('xb') as out:
                shutil.copyfileobj(src, out, 1024*1024)
            files.add(name)
    need(REQUIRED <= files, 'missing archive members: '+str(sorted(REQUIRED-files)))
    need({n for n in files if n.startswith('runtime/')} == {'runtime/receipt.json'} | {'runtime/'+n for n in FRAMES}, 'runtime archive inventory')
    need(not any(n.endswith('.part') or n=='independent-audit.failed.txt' for n in files), 'partial or failed archive evidence')


def git(source, *args):
    return subprocess.check_output(['git','-C',str(source),*args])


def exact_sources(root, source, commit):
    need(re.fullmatch(r'[0-9a-f]{40}',commit) and git(source,'rev-parse','HEAD').decode().strip()==commit and (root/'source_commit.txt').read_text().strip()==commit, 'source commit mismatch')
    paths = set(git(source,'ls-tree','-r','--name-only','-z',commit).decode().rstrip('\0').split('\0'))
    expected = SOURCES | {p for p in paths if re.fullmatch(r'scripts/ui/InfantryGuard[^/]*\.gd',p) or re.fullmatch(r'tests/android_guard_visual/[^/]+',p)}
    rows = manifest((root/'source.sha256').read_text(), expected)
    for name, digest in rows.items():
        data = git(source,'show',commit+':'+name)
        need(hashlib.sha256(data).hexdigest()==digest, 'source hash mismatch: '+name)
        need((source/name).is_file() and file_sha(source/name)==digest, 'checkout differs from source: '+name)
    generated = manifest((root/'generated.sha256').read_text(), GENERATED)
    for name, old, new in [('runner.gd',b'EXACT_SOURCE_SHA',commit.encode()),('runner.tscn',b'res://tests/android_guard_visual/runner.gd',b'res://qa_android_guard_visual/runner.gd')]:
        raw = git(source,'show',commit+':tests/android_guard_visual/'+name)
        need(raw.count(old)==1, 'generated runner anchor: '+name)
        need(hashlib.sha256(raw.replace(old,new)).hexdigest()==generated['qa_android_guard_visual/'+name], 'generated runner mismatch: '+name)
    return len(rows)


def device(root):
    def read(name):
        return (root/name).read_text()
    need(read('device_sdk.txt').strip()=='33' and 'x86_64' in read('device_abis.txt').strip().split(','), 'device API/ABI')
    need('package:'+PKG not in read('initial-packages.txt').splitlines() and 'Success' in read('install.txt').splitlines(), 'fresh install receipt')
    need("package: name='"+PKG+"'" in read('badging.txt') and re.search(r'certificate SHA-256 digest: [0-9a-fA-F]{64}',read('signing.txt')), 'APK package/signing receipt')
    digest = manifest(read('apk.sha256'),{APK})[APK]
    apk = root/'guard-visual-qa.apk'
    need(file_sha(apk)==digest, 'APK byte hash mismatch')
    with zipfile.ZipFile(apk) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and 'lib/x86_64/libgodot_android.so' in names and not any(re.match(r'lib/(arm64-v8a|armeabi-v7a|x86)/',n) for n in names), 'APK actual ABI inventory')
        need(read('entries.txt').splitlines()==names, 'APK entries receipt mismatch')
    log=read('runtime-logcat.txt')
    need('GUARD_ANDROID_VISUAL_PASS' in log and not re.search(r'GUARD_ANDROID_VISUAL_FAIL|SCRIPT ERROR:|Parse Error:|Assertion failed|GUARD_ANDROID_CHECK:',log,re.I), 'runtime log receipt')
    collected=read('collected.txt').splitlines()
    need(len(collected)==len(set(collected)) and set(collected)==FRAMES|{'receipt.json'} and not read('missing.txt').strip() and not read('collection-errors.txt').strip(), 'host collection receipt')
    return digest


def audit_archive(archive, expected_digest, source, commit):
    expected_digest=expected_digest.removeprefix('sha256:')
    need(re.fullmatch(r'[0-9a-f]{64}',expected_digest) and file_sha(archive)==expected_digest, 'archive SHA256 mismatch')
    with tempfile.TemporaryDirectory() as d:
        root=Path(d)
        unpack(archive,root)
        count=exact_sources(root,source,commit)
        digest=device(root)
        # Run the original trusted checkout's auditor, not the latest auditor.
        # A historical PASS remains scoped to its original contract.
        out=subprocess.check_output([sys.executable,'-B',str(source/'tools/review_guard_android_visual.py'),str(root),'--commit',commit,'--apk',str(root/'guard-visual-qa.apk')],cwd=source,text=True,timeout=180)
        report=json.loads(out)
        need(report==json.loads((root/'independent-audit.json').read_text()), 'independent report differs from exact-source replay')
        need(report.get('source_commit')==commit and report.get('apk_sha256')==digest and report.get('frames')==len(FRAMES), 'replay identity/inventory')
        return {'archive_sha256':expected_digest,'source_commit':commit,'source_files':count,'generated_files':2,'apk_sha256':digest,'frames':len(FRAMES),'audit_contract':'exact historical source only','report':report}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path);p.add_argument('--sha',required=True);p.add_argument('--source',type=Path,required=True);p.add_argument('--commit',required=True)
    a=p.parse_args()
    print(json.dumps(audit_archive(a.archive.resolve(),a.sha,a.source.resolve(),a.commit),indent=2))
