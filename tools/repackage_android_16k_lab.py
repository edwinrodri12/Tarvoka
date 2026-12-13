#!/usr/bin/env python3
"""One pinned debug APK, two rebuilt Godot 4.3 libraries, no production signing."""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from verify_android_native_elf import inspect_page_size, verify_apk, load_segments

ORIGINAL_SHA = 'd876264dc274e542a8406f29997a015af54fc618bc5b647c128a4a4b15e84034'
LIBRARIES = {
    'lib/arm64-v8a/libgodot_android.so': '87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8',
    'lib/arm64-v8a/libc++_shared.so': '77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754',
}
MIB = 1024 * 1024
SIGNATURE = re.compile(r'META-INF/(?:MANIFEST\.MF|[A-Za-z0-9_-]+\.(?:SF|RSA|DSA|EC))', re.I)


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    digest = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for chunk in iter(lambda: stream.read(MIB), b''):
            digest.update(chunk)
    return digest.hexdigest()


def inventory(archive):
    entries = archive.infolist()
    need(0 < len(entries) <= 20000 and sum(x.file_size for x in entries) <= 512*MIB, 'APK inventory too large')
    names = [x.filename for x in entries]
    need(len(names) == len(set(names)), 'Duplicate APK entry')
    need(all(not n.startswith('/') and '\\' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe APK entry')
    need(all(x.file_size <= 128*MIB and not x.flag_bits & 1 and x.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED) for x in entries), 'Unsupported APK member')
    need('AndroidManifest.xml' in names and 'classes.dex' in names, 'Missing Android Java payload')
    need({n for n in names if n.startswith('lib/') and n.endswith('.so')} == set(LIBRARIES), 'Unexpected native inventory')
    return entries


def payload(path):
    with zipfile.ZipFile(path) as archive:
        entries = inventory(archive)
        # Reading each member to EOF checks its CRC, including old signatures.
        result = {}
        for entry in entries:
            digest = sha(archive.read(entry))
            if not SIGNATURE.fullmatch(entry.filename):
                result[entry.filename] = (digest, entry.compress_type)
    return result


def compare(before, after):
    need(set(before) == set(after), 'Non-signature APK inventory changed')
    changed = {name for name in before if before[name] != after[name]}
    need(changed == set(LIBRARIES), 'Only the two native library payloads may change')
    for name, expected in LIBRARIES.items():
        need(after[name][0] == expected, 'Wrong replacement native digest: ' + name)
        need(after[name][1] == before[name][1], 'Native compression changed: ' + name)
    return {'unchanged_payload_members': len(before)-len(changed), 'changed_native_members': sorted(changed)}


def readelf(path, *args):
    return subprocess.check_output(['readelf', *args, str(path)], text=True, errors='strict', env={'LC_ALL':'C','PATH':'/usr/bin:/bin'})


def dynamic(path):
    text = readelf(path, '-dW')
    sonames = re.findall(r'\(SONAME\).*?\[([^]]+)\]', text)
    needed = re.findall(r'\(NEEDED\).*?\[([^]]+)\]', text)
    need(len(sonames) == 1 and needed, 'Missing ELF dynamic identity')
    symbols = set()
    for line in readelf(path, '--dyn-syms', '--wide').splitlines():
        cols = line.split()
        if len(cols) >= 8 and re.fullmatch(r'\d+:', cols[0]) and cols[4] in ('GLOBAL','WEAK') and cols[6] != 'UND':
            symbols.add(cols[7])
    need(bool(symbols), 'Empty dynamic symbol inventory')
    return sonames[0], set(needed), symbols


def native_contract(original, native_dir):
    result = {}
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(original) as archive:
        for name, expected in LIBRARIES.items():
            leaf = Path(name).name
            fresh = Path(native_dir)/leaf
            need(file_sha(fresh) == expected, 'Wrong native source SHA: ' + leaf)
            with fresh.open('rb') as stream:
                segments = load_segments(stream, fresh.stat().st_size, 16384)
            need(all(x['page_aligned'] for x in segments), 'Native ELF alignment failed: ' + leaf)
            old = Path(tmp)/leaf
            old.write_bytes(archive.read(name))
            old_soname, old_needed, old_symbols = dynamic(old)
            new_soname, new_needed, new_symbols = dynamic(fresh)
            need(old_soname == new_soname == leaf, 'Native SONAME changed')
            jni = {s for s in old_symbols if s.startswith('Java_') or s in ('JNI_OnLoad','JNI_OnUnload')}
            need(jni <= new_symbols, 'Original JNI export missing')
            if leaf == 'libgodot_android.so':
                need(len(jni) == 37 and old_needed == new_needed, 'Godot JNI/dependency contract changed')
            else:
                need(new_needed == old_needed | {'libm.so'}, 'Unexpected C++ dependency change')
            result[leaf] = {'sha256': expected, 'load_segments': segments, 'soname': new_soname,
                            'old_needed': sorted(old_needed), 'new_needed': sorted(new_needed),
                            'original_jni_exports_preserved': len(jni), 'all_dynamic_exports_equal': old_symbols == new_symbols}
    return result


def repack(original, native_dir, candidate):
    need(not candidate.exists() and not candidate.is_symlink(), 'Candidate must be a new path')
    with zipfile.ZipFile(original) as source, zipfile.ZipFile(candidate, 'x') as target:
        for item in inventory(source):
            if SIGNATURE.fullmatch(item.filename):
                continue
            data = (Path(native_dir)/Path(item.filename).name).read_bytes() if item.filename in LIBRARIES else source.read(item)
            # Fresh local headers: no stale signing block or alignment padding.
            info = zipfile.ZipInfo(item.filename, item.date_time)
            info.compress_type = item.compress_type
            info.external_attr = item.external_attr
            info.create_system = item.create_system
            info.comment = item.comment
            target.writestr(info, data)


def verify(original, native_dir, candidate):
    need(file_sha(original) == ORIGINAL_SHA, 'Wrong pinned input APK')
    verify_apk(original)
    native = native_contract(original, native_dir)
    change = compare(payload(original), payload(candidate))
    alignment = inspect_page_size(candidate, 16384)
    need(alignment['static_alignment_pass'], '16KiB candidate structural alignment failed')
    return {'scope':'experimental_debug_native_payload_replacement', 'original_apk_sha256':ORIGINAL_SHA,
            'candidate_apk_sha256':file_sha(candidate), 'payload':change, 'native_contract':native,
            'alignment':alignment, 'signature_verified_by_this_tool':False,
            'runtime_certified':False, 'production_template_changed':False,
            'limits':['No Android linker execution, full C++ ABI equivalence or store certification.',
                      'Original compressed native entries preserved; direct mmap ZIP alignment is not asserted for compressed entries.',
                      'Signature verification and manifest dumps are separate SDK steps.']}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--original',type=Path,required=True)
    p.add_argument('--native-dir',type=Path,required=True)
    p.add_argument('--candidate',type=Path,required=True)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--repack',action='store_true')
    args = p.parse_args()
    try:
        need(not args.out.exists() and not args.out.is_symlink() and args.out.resolve()!=args.candidate.resolve(), 'Report must be a new distinct path')
        need(file_sha(args.original)==ORIGINAL_SHA, 'Wrong pinned input APK')
        if args.repack:
            native_contract(args.original,args.native_dir)
            repack(args.original,args.native_dir,args.candidate)
        report = verify(args.original,args.native_dir,args.candidate)
        with args.out.open('x',encoding='utf-8') as stream:
            json.dump(report,stream,indent=2); stream.write('\n')
        print('PASS exact experimental native payload replacement; no runtime or signature claim')
    except (OSError,ValueError,RuntimeError,zipfile.BadZipFile,subprocess.CalledProcessError) as error:
        p.exit(1,'Native APK lab failed: '+str(error)+'\n')


if __name__ == '__main__':
    main()
