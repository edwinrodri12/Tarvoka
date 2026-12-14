#!/usr/bin/env python3
"""Prepare only the x86_64 release AAR of the official Godot 4.3 Gradle ZIP.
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
    DEBUG_AAR, GRADLE_SHA, copy_zip, inventory, source_updates,
)
from prepare_android_16k_apk_pair import digest, elf_contract, need
import hashlib
import struct

# Exact independently checked artifacts from native release run 49217736333.
NATIVE = {'libgodot_android.so':'f22f6706d2a84ad1af22b157c2e412015f2be78bdd3ccc9b8d98354f2e774461',
          'libc++_shared.so':'d5446923ff5c999142173c72ce4e3ac685d7cd41c63bf7341f44e8ca679ab10f'}
LIBS = {'jni/x86_64/'+n for n in NATIVE}


def inspect(raw):
    need(len(raw)>=64 and raw[:7]==b'\x7fELF\x02\x01\x01','Invalid ELF64')
    kind,machine,ver,_,off,_,_,eh,sz,count,*_=struct.unpack_from('<HHIQQQIHHHHHH',raw,16)
    need((kind,machine,ver,eh,sz)==(3,62,1,64,56) and 0<count<256 and 64<=off<=len(raw)-count*56,'Wrong x86_64 ELF')
    rows=[]
    for i in range(count):
        k,flags,pos,addr,_,files,mem,align=struct.unpack_from('<IIQQQQQQ',raw,off+i*56)
        if k==1:
            need(flags in (4,5,6) and 0<mem and files<=mem and pos+files<=len(raw) and align>=16384 and align&(align-1)==0 and pos%align==addr%align,'Invalid x86_64 PT_LOAD')
            rows.append(align)
    need(bool(rows),'Missing load segments')
    return dict(sha256=hashlib.sha256(raw).hexdigest(),page_size=16384,alignments=rows)

OFFICIAL = '492ed16bfca85c03125be370e29670e07b457085fce6e06e9bbbca5edb0b556a'
RELEASE_AAR = 'libs/release/godot-lib.template_release.aar'
GODOT = 'libgodot_android.so'
LIBC = 'libc++_shared.so'


def release_pins(godot_pin):
    need(godot_pin==NATIVE[GODOT], 'Expected exact independently verified x86 release Godot digest')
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
                path=root/name;path.write_bytes(z.read('jni/x86_64/'+name))
                before,after=elf_contract(path),elf_contract(native_dir/name)
                need(before['soname']==after['soname']==[name] and before['jni']==after['jni'],'Release JNI or SONAME mismatch: '+name)
                need(set(after['needed'])==set(before['needed'])|({'libm.so'} if name==LIBC else set()),'Release dependency mismatch: '+name)
                contracts[name]=dict(old=before,new=after)
        need(bool(contracts[GODOT]['old']['jni']),'Missing release Godot JNI exports')
        aar=copy_zip(old,new,{'jni/x86_64/'+name:native_dir/name for name in pins})
        need(all(aar['changed']['jni/x86_64/'+name]['after']==pin for name,pin in pins.items()),'Release native bytes changed')
        updates[RELEASE_AAR]=new
        repacked=copy_zip(template,staged,updates)
        need(set(repacked['changed'])=={'config.gradle','gradle/wrapper/gradle-wrapper.properties',RELEASE_AAR},'Unexpected release template changes')
        need(digest(template)==OFFICIAL and all(digest(native_dir/n)==p for n,p in pins.items()),'Input changed during preparation')
        report=dict(schema=1,status='PASS',template_sha256=OFFICIAL,prepared_sha256=digest(staged),
                    template=repacked,release_aar=aar,native_pins=pins,native_contracts=contracts,
                    loader=loader,gradle_distribution_sha256=GRADLE_SHA,
                    scope='Disposable x86_64 release AAR preparation; debug AAR and other ABI payloads unchanged; no Gradle build, signature or device proof')
        os.link(staged,output)
    return report


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('template','native_dir','output'):p.add_argument(name,type=Path)
    p.add_argument('--release-godot-sha256',required=True)
    a=p.parse_args();print(json.dumps(prepare(a.template,a.native_dir,a.output,a.release_godot_sha256),indent=2))


if __name__=='__main__':main()
