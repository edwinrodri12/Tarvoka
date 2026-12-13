#!/usr/bin/env python3
"""Repack an exact archived debug APK with a matched, experimental ARM64 pair.
No production key, no app publication, no runtime or API 36 certification.
The caller must zipalign/sign both outputs with the same disposable key.
"""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

ORIGINAL = '61948a7cc3651b7aeb68401a7052e9a579ad4102f083312bf79d3ab707c79929'
NATIVE = {
    'libgodot_android.so': '87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8',
    'libc++_shared.so': '77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754',
}
LIBS = {'lib/arm64-v8a/' + n for n in NATIVE}
SIGNATURES = {'META-INF/MANIFEST.MF', 'META-INF/ANDROIDD.SF', 'META-INF/ANDROIDD.RSA'}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def digest(path):
    with Path(path).open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid archive')
    need(all(n and not n.startswith('/') and '\\' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe archive path')
    need({n for n in names if n.startswith('lib/') and n.endswith('.so')} == LIBS, 'Unexpected native ABI inventory')
    return set(names)


def elf_contract(path):
    dyn = subprocess.check_output(['readelf', '-dW', str(path)], text=True)
    syms = subprocess.check_output(['readelf', '--dyn-syms', '-W', str(path)], text=True)
    jni = set()
    for line in syms.splitlines():
        fields = line.split()
        if len(fields) >= 8 and fields[0].endswith(':') and fields[6] != 'UND' and fields[7].startswith(('Java_', 'JNI_')):
            jni.add(fields[7])
    return dict(soname=re.findall(r'\(SONAME\).*?\[([^]]+)\]', dyn), needed=sorted(re.findall(r'\(NEEDED\).*?\[([^]]+)\]', dyn)), jni=sorted(jni))


def prepare(original, native_dir, output):
    original, native_dir, output = map(Path, (original, native_dir, output))
    need(digest(original) == ORIGINAL, 'Unexpected historical APK')
    need(not output.exists() and output.parent.is_dir(), 'Output directory must be new')
    need({p.name for p in native_dir.iterdir()} == set(NATIVE), 'Unexpected replacement inventory')
    replacements = {n: (native_dir / n).read_bytes() for n in NATIVE}
    need(all(sha(replacements[n]) == NATIVE[n] for n in NATIVE), 'Native artifact digest mismatch')
    with zipfile.ZipFile(original) as source, tempfile.TemporaryDirectory() as tmp:
        names = inventory(source)
        need({n for n in names if n.startswith('META-INF/')} == SIGNATURES, 'Unexpected historical signature entries')
        contracts = {}
        for n in NATIVE:
            old_path = Path(tmp) / n
            old_path.write_bytes(source.read('lib/arm64-v8a/' + n))
            old, new = elf_contract(old_path), elf_contract(native_dir / n)
            need(old['soname'] == new['soname'] == [n], 'Unexpected SONAME: ' + n)
            need(old['jni'] == new['jni'], 'JNI export set changed: ' + n)
            expected = set(old['needed']) | ({'libm.so'} if n == 'libc++_shared.so' else set())
            need(set(new['needed']) == expected, 'Unexpected dynamic dependencies: ' + n)
            contracts[n] = dict(old=old, new=new)
        need(len(contracts['libgodot_android.so']['old']['jni']) == 37, 'Unexpected JNI export count')
        output.mkdir()
        for variant in ('control', 'backport'):
            with zipfile.ZipFile(output / (variant + '-unsigned.apk'), 'x', allowZip64=False) as target:
                for item in source.infolist():
                    if item.filename in SIGNATURES:
                        continue
                    raw = replacements[Path(item.filename).name] if variant == 'backport' and item.filename in LIBS else source.read(item)
                    # Use the same stored-native layout for both variants. zipalign runs later.
                    info = zipfile.ZipInfo(item.filename, item.date_time)
                    info.compress_type = zipfile.ZIP_STORED if item.filename in LIBS else item.compress_type
                    info.external_attr = item.external_attr
                    target.writestr(info, raw)
    report = verify(original, output / 'control-unsigned.apk', output / 'backport-unsigned.apk')
    report['elf_contracts'] = contracts
    return report


def payload(z):
    names = inventory(z)
    # Signature metadata may differ after re-signing; no other exclusions.
    skipped = {n for n in names if re.fullmatch(r'META-INF/(MANIFEST\.MF|[A-Z0-9_-]{1,8}\.(SF|RSA|DSA|EC))', n)}
    return {n: sha(z.read(n)) for n in names - skipped}


def verify(original, control, backport):
    need(digest(original) == ORIGINAL, 'Unexpected historical APK')
    with zipfile.ZipFile(original) as a, zipfile.ZipFile(control) as b, zipfile.ZipFile(backport) as c:
        old, same, new = map(payload, (a, b, c))
        need(old == same, 'Control payload differs from original')
        need(old.keys() == new.keys(), 'Backport inventory differs')
        need({n for n in old if old[n] != new[n]} == LIBS, 'Backport changed unexpected payload')
        need(all(new['lib/arm64-v8a/' + n] == NATIVE[n] for n in NATIVE), 'Backport native digest mismatch')
        for z in (b, c):
            need(all(z.getinfo(n).compress_type == zipfile.ZIP_STORED for n in LIBS), 'Native libraries must be stored')
    return dict(schema=1, status='PASS', original_sha256=ORIGINAL, control_sha256=digest(control), backport_sha256=digest(backport), unchanged_payload_entries=len(old)-len(LIBS), changed_native_entries=sorted(LIBS), scope='Exact payload comparison only; signing, zip alignment and device runtime separate')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest='mode', required=True)
    a = sub.add_parser('prepare')
    for n in ('original', 'native_dir', 'output'):
        a.add_argument(n, type=Path)
    b = sub.add_parser('verify')
    for n in ('original', 'control', 'backport'):
        b.add_argument(n, type=Path)
    args = p.parse_args()
    try:
        row = prepare(args.original, args.native_dir, args.output) if args.mode == 'prepare' else verify(args.original, args.control, args.backport)
        print(json.dumps(row, indent=2))
    except (OSError, ValueError, zipfile.BadZipFile, subprocess.SubprocessError) as exc:
        p.exit(1, 'APK pair failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
