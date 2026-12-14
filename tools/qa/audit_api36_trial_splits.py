#!/usr/bin/env python3
"""Static payload proof for the exact disposable ARM64 API36 bundle trial."""
import argparse
import hashlib
import json
import re
import struct
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

PKG = 'com.edwinrodri12.tarvoka.bundleqa'
NS = '{http://schemas.android.com/apk/res/android}'
PIN = '55b4babb0b5d9dbd09f3cf625e141e78803e007eb7f74d755db895214f3089c3'
LIBS = {'lib/arm64-v8a/libc++_shared.so', 'lib/arm64-v8a/libgodot_android.so'}
PAGE = 16384


def need(ok, message):
    if not ok:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and len(names) <= 10000, 'Invalid ZIP inventory')
    for n in names:
        need(n and '\\' not in n and '\0' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')), 'Unsafe ZIP path')
    need(sum(i.file_size for i in z.infolist()) <= 1024**3, 'ZIP size limit')
    need(z.testzip() is None, 'ZIP CRC failure')
    return names


def expected_payload(aab):
    assets, libs = {}, {}
    with zipfile.ZipFile(aab) as z:
        names = inventory(z)
        for n in names:
            if n.endswith('/'):
                continue
            bits = n.split('/', 2)
            if len(bits) != 3:
                continue
            mod, kind, suffix = bits
            if kind == 'assets':
                key = 'assets/' + suffix
                need(mod in ('base','installTime') and key not in assets, 'Unexpected or duplicate bundle asset')
                assets[key] = (mod, digest(z.read(n)))
            elif kind == 'lib' and n.endswith('.so'):
                key = 'lib/' + suffix
                need(mod == 'base' and key in LIBS and key not in libs, 'Unexpected bundle library')
                libs[key] = digest(z.read(n))
    need(set(libs) == LIBS and {'assets/project.binary','assets/scenes/Main.tscn.remap'} <= assets.keys(), 'Missing runtime payload')
    return assets, libs


def manifest_identity(raw, *, mode='debug'):
    need(mode in ('debug','release'), 'Unexpected split mode')
    package = PKG if mode == 'debug' else 'com.edwinrodri12.tarvoka.releaseqa'
    need(len(raw) <= 2**20 and b'\0' not in raw and not re.search(br'<!\s*(DOCTYPE|ENTITY)\b',raw,re.I), 'Invalid manifest XML')
    root = ET.fromstring(raw)
    need(root.tag == 'manifest' and root.get('package') == package and root.get(NS+'versionCode') == '1', 'Wrong trial package/version')
    split = root.get('split','')
    need(not split or re.fullmatch(r'(?:config\.[A-Za-z0-9_]+|installTime(?:\.config\.[A-Za-z0-9_]+)?)',split), 'Unexpected split identity')
    need(root.get('configForSplit','') == ('installTime' if split.startswith('installTime.config.') else ''), 'Incorrect split attachment')
    if not split:
        sdk, app = root.findall('uses-sdk'), root.findall('application')
        need(len(sdk) == len(app) == 1 and sdk[0].get(NS+'minSdkVersion') == '23' and sdk[0].get(NS+'targetSdkVersion') == '36' and app[0].get(NS+'debuggable','false') == ('true' if mode == 'debug' else 'false') and app[0].get(NS+'testOnly','false') == 'false' and app[0].get(NS+'extractNativeLibs') == 'false', 'Wrong base trial manifest')
    if mode == 'release' and not split:
        from audit_api36_dex_delivery import identity
        identity(raw,mode)
    return split


def elf_offsets(raw, item, data):
    need(item.compress_type == zipfile.ZIP_STORED, 'Native APK entry compressed')
    pos = item.header_offset
    need(0 <= pos <= len(raw)-30 and raw[pos:pos+4] == b'PK\x03\x04', 'Invalid native ZIP header')
    name_len, extra_len = struct.unpack_from('<HH',raw,pos+26)
    start = pos+30+name_len+extra_len
    need(start % PAGE == 0 and start+len(data) <= len(raw), 'Native ZIP not aligned')
    need(len(data) >= 64 and data[:7] == b'\x7fELF\x02\x01\x01', 'Invalid ELF64')
    kind, machine, version, _, phoff, _, _, ehsize, phsize, count, _, _, _ = struct.unpack_from('<HHIQQQIHHHHHH',data,16)
    need((kind,machine,version,ehsize,phsize) == (3,183,1,64,56) and 0 < count < 65535 and 64 <= phoff <= len(data)-count*56, 'Wrong ARM64 ELF header')
    segments = 0
    for i in range(count):
        typ, _, offset, addr, _, filesz, memsz, align = struct.unpack_from('<IIQQQQQQ',data,phoff+i*56)
        if typ == 1:
            need(align >= PAGE and align & (align-1) == 0 and offset % align == addr % align and filesz <= memsz and offset+filesz <= len(data), 'ELF PT_LOAD not aligned')
            segments += 1
    need(segments > 0, 'Missing ELF PT_LOAD')
    return dict(zip_data_offset=start,load_segments=segments)


def collect(aab, apks, selected, manifests, *, pin=PIN, mode='debug'):
    need(mode in ('debug','release') and re.fullmatch(r'[0-9a-f]{64}',pin), 'Invalid split mode or pin')
    need(digest(aab.read_bytes()) == pin, 'Wrong experimental AAB digest')
    need(mode != 'release' or pin != PIN, 'Debug AAB pin not valid for release')
    expected_assets, expected_libs = expected_payload(aab)
    expected_profiles = {}
    if mode == 'release':
        from audit_api36_profile_delivery import profiles
        with zipfile.ZipFile(aab) as z: expected_profiles = profiles(z)
        need(not (expected_assets.keys() & expected_profiles.keys()), 'Profile path collides with game asset')
        expected_assets.update({n:('base',h) for n,h in expected_profiles.items()})
    members = {}
    with zipfile.ZipFile(apks) as z:
        names = inventory(z)
        need('toc.pb' in names and z.getinfo('toc.pb').file_size > 0, 'Missing APK set TOC')
        for n in names:
            if n.endswith('.apk'):
                k = (Path(n).name,digest(z.read(n)))
                members[k] = members.get(k,0)+1
    paths = sorted(selected.iterdir())
    need(1 < len(paths) <= 64 and all(p.is_file() and not p.is_symlink() and p.suffix == '.apk' for p in paths), 'Invalid selected APK inventory')
    need({p.name+'.xml' for p in paths} == {p.name for p in manifests.iterdir()}, 'Manifest receipt inventory differs')
    assets, libs, splits, native_receipts = {}, {}, {}, {}
    base_apk = None
    for p in paths:
        raw = p.read_bytes(); h = digest(raw)
        need(members.get((p.name,h)) == 1, 'Selected APK is not unique exact set member')
        split = manifest_identity((manifests/(p.name+'.xml')).read_bytes(),mode=mode)
        if not split: base_apk = p
        need(split not in splits, 'Duplicate split identity')
        owner = 'installTime' if split.startswith('installTime') else 'base'
        with zipfile.ZipFile(p) as z:
            names = inventory(z)
            need('AndroidManifest.xml' in names, 'Missing binary APK manifest')
            for n in names:
                if n.endswith('/'):
                    continue
                if n.startswith('assets/'):
                    need(n not in assets, 'Duplicate selected asset')
                    if n in expected_profiles: need(not split, 'Baseline profile outside base master split')
                    assets[n] = (owner,digest(z.read(n)))
                elif n.startswith('lib/') and n.endswith('.so'):
                    need(owner == 'base' and n in LIBS and n not in libs, 'Unexpected selected native')
                    data = z.read(n); libs[n] = digest(data)
                    native_receipts[n] = elf_offsets(raw,z.getinfo(n),data)
        splits[split] = dict(file=p.name,sha256=h,owner=owner)
    need('' in splits and 'installTime' in splits, 'Missing base/installTime master')
    need(assets == expected_assets, 'Selected asset bytes or module ownership differ')
    need(libs == expected_libs, 'Selected native payload differs')
    extra = {}
    if mode == 'release':
        from audit_api36_dex_delivery import compare
        extra = compare(aab,base_apk,[p for p in paths if p != base_apk])
        extra.update(generated_profile_entries=len(expected_profiles),generated_profile_sha256=expected_profiles)
    return dict(status='PASS',scope=f'Static disposable {mode} split payload; not Play or device certification',**extra,aab_sha256=pin,apks_sha256=digest(apks.read_bytes()),splits=splits,asset_entries=len(assets)-len(expected_profiles),asset_inventory_sha256=digest(json.dumps(assets,sort_keys=True,separators=(',',':')).encode()),native_sha256=libs,native_alignment=native_receipts)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for n in ('aab','apks','selected','manifests'):
        p.add_argument(n,type=Path)
    p.add_argument('--mode',choices=('debug','release'),default='debug')
    p.add_argument('--aab-sha256',default=PIN)
    a = p.parse_args()
    print(json.dumps(collect(a.aab,a.apks,a.selected,a.manifests,pin=a.aab_sha256,mode=a.mode),indent=2))


if __name__ == '__main__':
    main()
