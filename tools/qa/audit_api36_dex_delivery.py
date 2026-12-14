#!/usr/bin/env python3
"""Narrow Godot 4.3 API36 bundle identity and DEX byte parity checks.
Manifest XML must be dumped from the same AAB/APK by trusted SDK tools.
No claim of complete DEX verification, signer trust or Android execution.
"""
import argparse
import hashlib
import json
import re
import struct
import xml.etree.ElementTree as ET
import zipfile
import zlib
from pathlib import Path

NS = '{http://schemas.android.com/apk/res/android}'
DIST = '{http://schemas.android.com/apk/distribution}'
PKGS = {'debug': 'com.edwinrodri12.tarvoka.bundleqa', 'release': 'com.edwinrodri12.tarvoka.releaseqa'}
DEX = re.compile(r'classes(?:[2-9]|[1-9][0-9]+)?\.dex')
MAX_DEX = 64*1024**2


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def xml_root(raw):
    need(isinstance(raw, bytes) and 0 < len(raw) <= 2**20 and b'\0' not in raw and not re.search(br'<!\s*(DOCTYPE|ENTITY)\b',raw,re.I), 'Invalid manifest XML')
    return ET.fromstring(raw)


def identity(raw, mode):
    root = xml_root(raw)
    need(mode in PKGS and root.tag == 'manifest' and root.get('package') == PKGS[mode] and not root.get('split'), 'Wrong base package')
    need(root.get(NS+'versionCode') == '1' and root.get(NS+'versionName') == '0.1.0', 'Wrong trial version')
    sdk, apps = root.findall('uses-sdk'), root.findall('application')
    need(len(sdk)==len(apps)==1 and sdk[0].get(NS+'minSdkVersion')=='23' and sdk[0].get(NS+'targetSdkVersion')=='36', 'Wrong API contract')
    app=apps[0]
    need(app.get(NS+'debuggable','false') == ('true' if mode=='debug' else 'false') and app.get(NS+'testOnly','false')=='false', 'Wrong debug/test mode')
    need(app.get(NS+'extractNativeLibs')=='false' and app.get(NS+'allowBackup')=='false', 'Wrong native mapping or backup policy')
    launchers=[]
    for node in list(app.findall('activity'))+list(app.findall('activity-alias')):
        for intent in node.findall('intent-filter'):
            actions={n.get(NS+'name') for n in intent.findall('action')}
            cats={n.get(NS+'name') for n in intent.findall('category')}
            if 'android.intent.action.MAIN' in actions and 'android.intent.category.LAUNCHER' in cats:
                need(node.get(NS+'exported')=='true' and node.get(NS+'enabled','true')=='true' and app.get(NS+'enabled','true')=='true', 'Disabled launcher')
                launchers.append(node.get(NS+'name'))
    need(launchers==['com.godot.game.GodotApp'], 'Unexpected launcher inventory')
    return dict(package=PKGS[mode],version_code=1,version_name='0.1.0',min_sdk=23,target_sdk=36,debuggable=mode=='debug',launcher=launchers[0])


def delivery(raw, config, mode):
    root=xml_root(raw)
    need(root.tag=='manifest' and root.get('package')==PKGS[mode] and root.get('split')=='installTime', 'Wrong installTime identity')
    modules=root.findall(DIST+'module')
    need(len(modules)==1 and modules[0].get(DIST+'type')=='asset-pack', 'Wrong installTime module')
    mod=modules[0]; ds=mod.findall(DIST+'delivery'); fs=mod.findall(DIST+'fusing')
    need(len(ds)==1 and [x.tag for x in ds[0]]==[DIST+'install-time'], 'Non-install-time delivery')
    children=list(ds[0][0]); need(len(children)<=1 and all(x.tag==DIST+'removable' and x.get(DIST+'value')=='false' and not list(x) for x in children), 'Conditional/removable install-time delivery')
    need(len(fs)==1 and fs[0].get(DIST+'include')=='true', 'Install-time fusing disabled')
    native=config.get('optimizations',{}).get('uncompressNativeLibraries',{})
    need(native.get('enabled') is True and native.get('alignment') in ('PAGE_ALIGNMENT_16K','PAGE_ALIGNMENT_64K'), 'Native direct-map policy missing')
    return dict(module='installTime',delivery='install-time',fused=True,alignment=native['alignment'])


def inventory(z):
    names=z.namelist()
    need(len(names)==len(set(names)) and len(names)<=20000 and sum(i.file_size for i in z.infolist())<=2*1024**3, 'Invalid ZIP inventory')
    need(all(n and '\\' not in n and '\0' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe ZIP path')
    return names


def dex_receipt(raw):
    need(112<=len(raw)<=MAX_DEX and re.fullmatch(rb'dex\n(?:035|037|038|039|040)\x00',raw[:8]), 'Unsupported DEX header')
    size, header, endian=struct.unpack_from('<III',raw,32)
    need((size,header,endian)==(len(raw),112,0x12345678), 'DEX header bounds mismatch')
    need(hashlib.sha1(raw[32:]).digest()==raw[12:32] and zlib.adler32(raw[12:])==struct.unpack_from('<I',raw,8)[0], 'DEX internal integrity mismatch')
    return dict(sha256=sha(raw),bytes=len(raw),version=raw[4:7].decode('ascii'))


def dex_inventory(z, bundle=False):
    rows={}
    for name in inventory(z):
        if not name.endswith('.dex'):continue
        key=name[len('base/dex/'):] if bundle and name.startswith('base/dex/') else name
        need((not bundle or name.startswith('base/dex/')) and DEX.fullmatch(key) and key not in rows, 'Unexpected DEX placement: '+name)
        need(112<=z.getinfo(name).file_size<=MAX_DEX,'DEX size limit')
        rows[key]=dex_receipt(z.read(name))
    if rows:
        need(set(rows)=={'classes.dex'}|{f'classes{i}.dex' for i in range(2,len(rows)+1)}, 'Noncontiguous DEX inventory')
    return rows


def compare(aab, base_apk, other_apks=()):
    with zipfile.ZipFile(aab) as a, zipfile.ZipFile(base_apk) as b:
        expected,actual=dex_inventory(a,True),dex_inventory(b)
    need(bool(expected) and expected==actual, 'Base APK DEX bytes differ from AAB')
    for path in other_apks:
        with zipfile.ZipFile(path) as z:need(not dex_inventory(z), 'Non-base split contains DEX')
    return dict(dex=expected,dex_entries=len(expected),dex_bytes=sum(x['bytes'] for x in expected.values()))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('aab',type=Path);p.add_argument('apk',type=Path);p.add_argument('--base-manifest',required=True,type=Path);p.add_argument('--apk-manifest',required=True,type=Path);p.add_argument('--pack-manifest',required=True,type=Path);p.add_argument('--config',required=True,type=Path);p.add_argument('--mode',choices=tuple(PKGS),required=True)
    a=p.parse_args()
    one=identity(a.base_manifest.read_bytes(),a.mode);two=identity(a.apk_manifest.read_bytes(),a.mode)
    need(one==two,'Base and APK identity differs')
    print(json.dumps(dict(status='PASS',identity=one,delivery=delivery(a.pack_manifest.read_bytes(),json.loads(a.config.read_text()),a.mode),**compare(a.aab,a.apk),scope='Static manifest policy and DEX byte parity only'),indent=2))


if __name__=='__main__':main()
