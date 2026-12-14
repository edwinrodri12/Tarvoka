#!/usr/bin/env python3
"""Compare game-resource topology against the exact lifecycle-tested source tree.
Release/debug byte differences are reported, not interpreted as semantic equality.
The pinned reference is the APK that passed Android lifecycle run 49205035434.
"""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path

REFERENCE_ARCHIVE='d072e8b2e9db7c671a793ce41206ea2a5c312fcb40f6992a3ea1077529f65b45'
REFERENCE_APK='d4ad8d5a5ccd1724f8bcebcaaf39268bc57fe39937ffb764ea195b93f6296507'
REFERENCE_SOURCE='9a6e76a4b98d5a7b5d55e8291d9cf5bc6e15bbe1'
RELEASE_SOURCE='bbb9f3f1e2249ecdd347947f918170fbe6601302'
TREE='e517e5cf3d589ba395e19d71a59165d7aa707018'
APK='TARVOKA-playable-emulator-qa.apk'
REMAP=re.compile(rb'\[remap\]\n\npath="res://([^"\n]+)"\n\x00?')


def need(ok,message):
    if not ok:raise ValueError(message)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def inventory(z):
    names=z.namelist()
    need(len(names)==len(set(names)) and len(names)<=20000 and sum(i.file_size for i in z.infolist())<=2*1024**3,'Invalid ZIP inventory')
    need(all(n and '\\' not in n and '\0' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names),'Unsafe ZIP path')
    need(z.testzip() is None,'ZIP CRC failure')
    return names


def collect(z,bundle):
    hashes,links={},{}
    for n in inventory(z):
        if n.endswith('/'):continue
        if bundle:
            bits=n.split('/',2)
            if len(bits)!=3 or bits[1]!='assets':continue
            need(bits[0] in ('base','installTime'),'Unexpected game module')
            key=bits[2]
            if key!='_cl_':need(bits[0]=='installTime','Game asset outside install-time pack: '+key)
        else:
            if not n.startswith('assets/'):continue
            key=n[len('assets/'):]
        if key=='_cl_':continue  # export command-line options are not game resources
        need(key not in hashes and 0<z.getinfo(n).file_size<=128*1024**2,'Duplicate or empty game asset: '+key)
        raw=z.read(n);hashes[key]=sha(raw)
        if key.endswith('.remap'):
            match=REMAP.fullmatch(raw);need(match is not None,'Unexpected remap syntax: '+key)
            links[key]=[match[1].decode('utf-8')]
        elif key.endswith('.import'):
            targets=re.findall(rb'^path(?:\.[A-Za-z0-9_]+)?="res://([^"\n]+)"\r?$',raw,re.M)
            need(bool(targets),'Missing import target: '+key)
            links[key]=sorted({x.decode('utf-8') for x in targets})
    need({'project.binary','scenes/Main.tscn.remap','scripts/ui/Main.gd.remap'}<=hashes.keys(),'Missing game entry points')
    for src,targets in links.items():
        need(all(t in hashes for t in targets),'Unresolved resource reference: '+src)
    return hashes,links


def compare(reference,candidate):
    old,old_links=collect(reference,False);new,new_links=collect(candidate,True)
    missing=sorted(old.keys()-new.keys());extra=sorted(new.keys()-old.keys())
    need(not missing and not extra,'Game asset inventory differs: missing='+str(missing)+' extra='+str(extra))
    need(old_links==new_links,'Resource remap graph differs')
    changed=sorted(n for n in old if old[n]!=new[n]);unchanged=len(old)-len(changed)
    return dict(asset_entries=len(old),remap_entries=len(old_links),identical_bytes=unchanged,changed_bytes=changed,graph_sha256=sha(json.dumps(old_links,sort_keys=True,separators=(',',':')).encode()))


def audit(reference_archive,aab,aab_pin,source_tree):
    need(source_tree==TREE and re.fullmatch(r'[0-9a-f]{64}',aab_pin),'Wrong source tree or release digest')
    need(sha(reference_archive.read_bytes())==REFERENCE_ARCHIVE and sha(aab.read_bytes())==aab_pin,'Wrong archive or AAB digest')
    with zipfile.ZipFile(reference_archive) as outer:
        inventory(outer);raw=outer.read(APK)
        need(sha(raw)==REFERENCE_APK and outer.read('apk.sha256').decode().split()==[REFERENCE_APK,APK] and outer.read('source_commit.txt').decode().strip()==REFERENCE_SOURCE,'Wrong lifecycle reference APK')
        with zipfile.ZipFile(io.BytesIO(raw)) as old,zipfile.ZipFile(aab) as new:result=compare(old,new)
    return dict(status='PASS',source_tree=TREE,reference_source=REFERENCE_SOURCE,release_source=RELEASE_SOURCE,reference_apk_sha256=REFERENCE_APK,aab_sha256=aab_pin,**result,scope='Resource names and resolved remap graph only; byte differences reported, no semantic or device certification')


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('reference_archive',type=Path);p.add_argument('aab',type=Path);p.add_argument('--aab-sha256',required=True);p.add_argument('--source-tree',required=True)
    a=p.parse_args();print(json.dumps(audit(a.reference_archive,a.aab,a.aab_sha256,a.source_tree),indent=2))


if __name__=='__main__':main()
