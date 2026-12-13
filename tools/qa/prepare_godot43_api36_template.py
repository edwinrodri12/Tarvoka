#!/usr/bin/env python3
"""Prepare a disposable Godot 4.3 Gradle source ZIP for an ARM64 DEBUG AAB.
No Gradle execution, release engine replacement, signature or Play approval.
"""
import argparse
import copy
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

from prepare_android_16k_apk_pair import NATIVE, digest, elf_contract, need, sha
from audit_android_native_loader import audit as loader_audit

SOURCE_PINS = {
    'config.gradle': 'eb9ad9de059e25b625cf4ffc8bf04fe19b9557a9',
    'build.gradle': '01d5d9ef9294268657d206591a6bd14ee990ac9f',
    'settings.gradle': 'dcac44e393edfcff472c27cb8bfa086d4b42ef0e',
    'gradle.properties': '2b6468c95e170738e716f61aaf0c5893a9370595',
    'assetPacks/installTime/build.gradle': '46fa046ed4f9522e5973190d5c99ab171ed659e6',
    'gradle/wrapper/gradle-wrapper.properties': '471fefaf90566bb52e31dd04c3bc140b9df2fe0c',
}
WRAPPER = 'gradle/wrapper/gradle-wrapper.properties'
GRADLE_SHA = 'f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6'
DEBUG_AAR = 'libs/debug/godot-lib.template_debug.aar'
LIBS = {'jni/arm64-v8a/'+n for n in NATIVE}
REPLACEMENTS = (
    ("androidGradlePlugin: '8.2.0'", "androidGradlePlugin: '8.10.1'"),
    ('compileSdk         : 34', 'compileSdk         : 36'),
    ('targetSdk          : 34', 'targetSdk          : 36'),
    ("buildTools         : '34.0.0'", "buildTools         : '35.0.0'"),
    ("kotlinVersion      : '1.9.20'", "kotlinVersion      : '2.2.21'"),
    ("ndkVersion         : '23.2.8568313'", "ndkVersion         : '28.1.13356709'"),
)


def git_blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def inventory(z):
    names = z.namelist()
    need(len(names) <= 20000 and len(names) == len(set(names)), 'Invalid ZIP inventory')
    need(all(n and not n.startswith('/') and '\\' not in n and '\0' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe ZIP path')
    need(len({n.rstrip('/') for n in names}) == len(names), 'Ambiguous file/directory path')
    need(all(not (i.flag_bits & 1) and ((i.external_attr >> 16) & 0o170000) != 0o120000 and i.file_size <= 512*1024*1024 for i in z.infolist()), 'Encrypted, linked or oversized ZIP member')
    need(sum(i.file_size for i in z.infolist()) <= 2*1024**3, 'ZIP size limit')
    return set(names)


def payload(z):
    rows = {}
    for name in sorted(inventory(z)):
        with z.open(name) as stream:
            rows[name] = hashlib.file_digest(stream,'sha256').hexdigest()
    return rows


def replace_once(text, old, new):
    need(text.count(old) == 1, 'Unexpected template anchor: '+old)
    return text.replace(old,new,1)


def source_updates(z):
    names = inventory(z)
    need(set(SOURCE_PINS) <= names, 'Missing official Gradle source files')
    for name,pin in SOURCE_PINS.items():
        need(z.getinfo(name).file_size <= 1024*1024 and git_blob(z.read(name)) == pin, 'Official Gradle source differs: '+name)
    config = z.read('config.gradle').decode('utf-8')
    for old,new in REPLACEMENTS:
        config = replace_once(config,old,new)
    wrapper = z.read(WRAPPER).decode('utf-8')
    need('distributionSha256Sum' not in wrapper and wrapper.endswith('\n'), 'Unexpected wrapper checksum or ending')
    wrapper = replace_once(wrapper,'gradle-8.2-bin.zip','gradle-8.11.1-bin.zip')
    wrapper += 'distributionSha256Sum='+GRADLE_SHA+'\n'
    return {'config.gradle':config.encode(), WRAPPER:wrapper.encode()}


def copy_zip(source, target, updates):
    with zipfile.ZipFile(source) as a, zipfile.ZipFile(target,'x',allowZip64=False) as b:
        old = payload(a)
        need(set(updates) <= old.keys(), 'Replacement member absent')
        for item in a.infolist():
            value = updates.get(item.filename)
            with b.open(copy.copy(item),'w') as out:
                if isinstance(value,bytes):
                    out.write(value)
                elif isinstance(value,Path):
                    with value.open('rb') as stream:
                        shutil.copyfileobj(stream,out,1024*1024)
                else:
                    with a.open(item) as stream:
                        shutil.copyfileobj(stream,out,1024*1024)
    with zipfile.ZipFile(target) as b:
        new = payload(b)
    expected = dict(old,**{n:sha(v) if isinstance(v,bytes) else digest(v) for n,v in updates.items()})
    need(new == expected and {n for n in old if old[n]!=new[n]} == set(updates), 'Unexpected repacked payload')
    return dict(entries=len(old),changed={n:{'before':old[n],'after':new[n]} for n in sorted(updates)})


def prepare(template, pin, native_dir, output):
    template,native_dir,output = map(Path,(template,native_dir,output))
    need(template.is_file() and re.fullmatch(r'[0-9a-f]{64}',pin) and digest(template)==pin, 'Official template SHA-256 mismatch')
    need(not output.exists() and output.parent.is_dir() and output.suffix=='.zip', 'Output must be a new ZIP')
    loader = loader_audit(native_dir)
    with tempfile.TemporaryDirectory(prefix='tarvoka-api36-',dir=output.parent) as work:
        root=Path(work); old=root/'old.aar'; new=root/'new.aar'; staged=root/'template.zip'
        with zipfile.ZipFile(template) as z:
            updates=source_updates(z)
            need(DEBUG_AAR in inventory(z), 'Missing official debug AAR')
            with z.open(DEBUG_AAR) as inp, old.open('xb') as out:
                shutil.copyfileobj(inp,out,1024*1024)
        contracts={}
        with zipfile.ZipFile(old) as z:
            need(LIBS <= inventory(z) and 'classes.jar' in z.namelist(), 'Missing debug AAR runtime or Java classes')
            for name in NATIVE:
                path=root/name
                path.write_bytes(z.read('jni/arm64-v8a/'+name))
                before,after=elf_contract(path),elf_contract(native_dir/name)
                need(before['soname']==after['soname']==[name] and before['jni']==after['jni'], 'AAR JNI or SONAME mismatch: '+name)
                need(set(after['needed'])==set(before['needed'])|({'libm.so'} if name=='libc++_shared.so' else set()), 'AAR dependency mismatch: '+name)
                contracts[name]=dict(old=before,new=after)
        need(len(contracts['libgodot_android.so']['old']['jni'])==37, 'Unexpected debug AAR JNI count')
        aar=copy_zip(old,new,{'jni/arm64-v8a/'+name:native_dir/name for name in NATIVE})
        need(all(aar['changed']['jni/arm64-v8a/'+name]['after']==NATIVE[name] for name in NATIVE),'Native pin changed during preparation')
        updates[DEBUG_AAR]=new
        repacked=copy_zip(template,staged,updates)
        need(digest(template)==pin and all(digest(native_dir/n)==NATIVE[n] for n in NATIVE), 'Input changed during preparation')
        report=dict(schema=1,status='PASS',template_sha256=pin,prepared_sha256=digest(staged),template=repacked,debug_aar=aar,native_contracts=contracts,loader=loader,gradle_distribution_sha256=GRADLE_SHA,scope='Disposable ARM64 debug AAB template preparation only; release AAR and other ABIs unchanged; no Gradle execution or release approval')
        os.link(staged,output)  # same filesystem; fail if destination already exists
    return report


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('template',type=Path);p.add_argument('native_dir',type=Path);p.add_argument('output',type=Path)
    p.add_argument('--template-sha256',required=True)
    a=p.parse_args()
    try:
        print(json.dumps(prepare(a.template,a.template_sha256,a.native_dir,a.output),indent=2))
    except (OSError,ValueError,KeyError,zipfile.BadZipFile,subprocess.SubprocessError) as exc:
        p.exit(1,'API36 template preparation failed: '+str(exc)+'\n')


if __name__=='__main__':main()
