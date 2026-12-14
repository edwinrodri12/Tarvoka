#!/usr/bin/env python3
"""Prepare only the ARM64 release AAR of the official Godot 4.3 Gradle ZIP.
The release library pin must come from separately verified native-build evidence.
No build, signing, installation, or commercial approval.
"""
import argparse
import json
import os
import re
import shutil
import tempfile
import zipfile
from pathlib import Path

from prepare_godot43_api36_template import (
    DEBUG_AAR, GRADLE_SHA, LIBS, copy_zip, inventory, source_updates,
)
from prepare_android_16k_apk_pair import NATIVE, digest, elf_contract, need
from audit_android_native_loader import inspect

OFFICIAL = '492ed16bfca85c03125be370e29670e07b457085fce6e06e9bbbca5edb0b556a'
RELEASE_AAR = 'libs/release/godot-lib.template_release.aar'
GODOT = 'libgodot_android.so'
LIBC = 'libc++_shared.so'


def release_pins(godot_pin):
    need(isinstance(godot_pin,str) and re.fullmatch(r'[0-9a-f]{64}',godot_pin)
         and godot_pin not in (NATIVE[GODOT],NATIVE[LIBC]), 'Expected independent release Godot digest, not debug or libc++')
    return {GODOT:godot_pin,LIBC:NATIVE[LIBC]}


def prepare(template,native_dir,output,release_pin):
    template,native_dir,output=map(Path,(template,native_dir,output))
    pins=release_pins(release_pin)
    need(template.is_file() and not template.is_symlink() and digest(template)==OFFICIAL,'Official template SHA-256 mismatch')
    need(not output.exists() and not output.is_symlink() and output.parent.is_dir() and output.suffix=='.zip','Output must be a new ZIP')
    need(native_dir.is_dir() and {p.name for p in native_dir.iterdir()}==set(pins),'Unexpected release native inventory')
    loader={}
    for name,pin in pins.items():
        source=native_dir/name
        need(source.is_file() and not source.is_symlink() and digest(source)==pin,'Release native pin mismatch: '+name)
        loader[name]=inspect(source.read_bytes())
        need(loader[name]['sha256']==pin and loader[name]['page_size']==16384,'Release loader evidence mismatch')
    with tempfile.TemporaryDirectory(prefix='tarvoka-api36-release-',dir=output.parent) as work:
        root=Path(work);old=root/'official-release.aar';new=root/'patched-release.aar';staged=root/'template.zip'
        with zipfile.ZipFile(template) as z:
            updates=source_updates(z)
            need({RELEASE_AAR,DEBUG_AAR}<=inventory(z),'Missing official release or debug AAR')
            with z.open(RELEASE_AAR) as inp,old.open('xb') as out:shutil.copyfileobj(inp,out,1024*1024)
        contracts={}
        with zipfile.ZipFile(old) as z:
            need(LIBS<=inventory(z) and 'classes.jar' in z.namelist(),'Missing release runtime or Java classes')
            for name in pins:
                path=root/name;path.write_bytes(z.read('jni/arm64-v8a/'+name))
                before,after=elf_contract(path),elf_contract(native_dir/name)
                need(before['soname']==after['soname']==[name] and before['jni']==after['jni'],'Release JNI or SONAME mismatch: '+name)
                need(set(after['needed'])==set(before['needed'])|({'libm.so'} if name==LIBC else set()),'Release dependency mismatch: '+name)
                contracts[name]=dict(old=before,new=after)
        need(bool(contracts[GODOT]['old']['jni']),'Missing release Godot JNI exports')
        aar=copy_zip(old,new,{'jni/arm64-v8a/'+name:native_dir/name for name in pins})
        need(all(aar['changed']['jni/arm64-v8a/'+name]['after']==pin for name,pin in pins.items()),'Release native bytes changed')
        updates[RELEASE_AAR]=new
        repacked=copy_zip(template,staged,updates)
        need(set(repacked['changed'])=={'config.gradle','gradle/wrapper/gradle-wrapper.properties',RELEASE_AAR},'Unexpected release template changes')
        need(digest(template)==OFFICIAL and all(digest(native_dir/n)==p for n,p in pins.items()),'Input changed during preparation')
        report=dict(schema=1,status='PASS',template_sha256=OFFICIAL,prepared_sha256=digest(staged),
                    template=repacked,release_aar=aar,native_pins=pins,native_contracts=contracts,
                    loader=loader,gradle_distribution_sha256=GRADLE_SHA,
                    scope='Disposable ARM64 release AAR preparation; debug AAR and other ABI payloads unchanged; no Gradle build, signature or device proof')
        os.link(staged,output)
    return report


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('template','native_dir','output'):p.add_argument(name,type=Path)
    p.add_argument('--release-godot-sha256',required=True)
    a=p.parse_args();print(json.dumps(prepare(a.template,a.native_dir,a.output,a.release_godot_sha256),indent=2))


if __name__=='__main__':main()
