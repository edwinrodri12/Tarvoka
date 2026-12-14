#!/usr/bin/env python3
"""Bind a successful native release build to exact artifacts and derive AAB pins.
Metadata must originate from the authenticated GitHub Actions API. Static ELF
and provenance only; this does not attest Android loading or commercial signing.
"""
import argparse
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

RUN=49213770156
REPO=1450879714
SOURCE='f00e16a8d9d999358bb78fa7dd1e731fae0c4278'
BRANCH='faro/android-16k-native-backport-staged-20261213'
WORKFLOW='.github/workflows/android-godot43-native-16k-release-trial.yml'
ENGINE='77dcf97d82cbfe4e4615475fa52ca03da645dbd8'
COMMAND='scons platform=android target=template_release arch=arm64 production=yes debug_symbols=no generate_apk=no -j2'
PATCH='257b2e875c4905338d8f48668285ef34a07ad4751bb1d48b93f347aedadd20fd'
DEBUG='87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8'
LIBC='77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754'
GODOT='libgodot_android.so'; STL='libc++_shared.so'
ROLES={'native':'godot43-native-16k-arm64-release-experimental','evidence':'godot43-native-16k-release-trial-evidence'}


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def file_sha(path):
    with Path(path).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()


def metadata(run,artifacts):
    need(run['id']==RUN and run['head_sha']==SOURCE and run['head_branch']==BRANCH and run['path']==WORKFLOW and run['event']=='push' and run['status']=='completed' and run['conclusion']=='success' and run['run_attempt']==1 and run['repository']['id']==run['head_repository']['id']==REPO,'Wrong or unsuccessful release run')
    result={}
    for role,name in ROLES.items():
        rows=[x for x in artifacts['artifacts'] if x['name']==name]
        need(len(rows)==1,'Ambiguous/missing artifact '+role)
        row=rows[0]
        need(type(row['id']) is int and row['id']>0 and row['expired'] is False and re.fullmatch(r'sha256:[0-9a-f]{64}',row['digest']) and row['workflow_run']['id']==RUN and row['workflow_run']['head_sha']==SOURCE and row['workflow_run']['repository_id']==row['workflow_run']['head_repository_id']==REPO and row['workflow_run']['head_branch']==BRANCH,'Invalid artifact provenance '+role)
        result[role+'_artifact_id']=row['id'];result[role+'_archive_sha256']=row['digest'][7:]
    need(result['native_artifact_id']!=result['evidence_artifact_id'],'Duplicate artifact identity')
    return result


def segments(raw):
    need(len(raw)>=64 and raw[:7]==b'\x7fELF\x02\x01\x01','Invalid ELF64 header')
    kind,machine,ver,_,phoff,_,_,ehsize,phsize,count,*_=struct.unpack_from('<HHIQQQIHHHHHH',raw,16)
    need((kind,machine,ver,ehsize,phsize)==(3,183,1,64,56) and 0<count<256 and 64<=phoff<=len(raw)-count*56,'Not supported ARM64 ELF')
    rows=[]
    for i in range(count):
        typ,flags,offset,addr,_,filesz,memsz,align=struct.unpack_from('<IIQQQQQQ',raw,phoff+i*56)
        if typ!=1:continue
        need(flags in (4,5,6) and 0<memsz and filesz<=memsz and offset+filesz<=len(raw) and align>=16384 and align&(align-1)==0 and offset%align==addr%align,'ELF load alignment/bounds/permissions mismatch')
        rows.append(dict(index=i,offset=offset,vaddr=addr,file_size=filesz,memory_size=memsz,alignment=align,aligned=True))
    need(bool(rows),'No load segments')
    return rows


def verify(run,artifacts,native,evidence):
    pin=metadata(run,artifacts)
    for role,path in (('native',native),('evidence',evidence)):
        need(Path(path).stat().st_size<=256*1024**2 and file_sha(path)==pin[role+'_archive_sha256'],'Wrong '+role+' archive digest')
    with zipfile.ZipFile(native) as n,zipfile.ZipFile(evidence) as e:
        for z in (n,e):
            names=z.namelist();need(len(names)==len(set(names)) and len(names)<=256 and sum(i.file_size for i in z.infolist())<=512*1024**2,'Invalid artifact inventory')
            need(all(re.fullmatch(r'[A-Za-z0-9_.+-]+',x) and x not in ('.','..') for x in names),'Unexpected artifact path')
            need(z.testzip() is None,'Artifact CRC failure')
        need(set(n.namelist())=={GODOT,STL},'Wrong native inventory')
        def txt(name):return e.read(name).decode('utf-8').strip()
        need(txt('tarvoka-qa-commit.txt')==SOURCE and txt('native-build-command.txt')==COMMAND,'Wrong source/build mode')
        patch=e.read('native-backport.patch')
        need(sha(patch)==PATCH and patch==e.read('native-backport-after-build.patch'),'Unexpected source patch or build source drift')
        applied=json.loads(txt('source-applied.json')); dry=json.loads(txt('source-dry-run.json'))
        need(applied['status']==dry['status']=='PASS' and applied['applied'] is True and dry['applied'] is False and applied['engine_commit']==dry['engine_commit']==ENGINE and applied['ndk']==dry['ndk']=='28.1.13356709' and applied['files']==dry['files'],'Wrong source preparation receipt')
        need(set(txt('changed-source-files.txt').splitlines())==set(applied['files'])=={'platform/android/SCsub','platform/android/detect.py','platform/android/java/app/config.gradle'},'Wrong modified source inventory')
        need(re.findall(r'^Pkg\.Revision\s*=\s*(\S+)\s*$',txt('ndk-source.properties'),re.M)==['28.1.13356709'],'Wrong NDK version')
        alignment=json.loads(txt('native-alignment.json'))
        need(alignment['schema']==1 and alignment['status']=='PASS' and alignment['abi']=='arm64-v8a' and set(alignment['libraries'])=={GODOT,STL},'Wrong alignment receipt')
        result={}
        for name in (GODOT,STL):
            raw=n.read(name);h=sha(raw)
            need(h!=DEBUG if name==GODOT else h==LIBC,'Debug engine or wrong libc++')
            row=dict(sha256=h,bytes=len(raw),segments=segments(raw),passed=True)
            need(row==alignment['libraries'][name],'ELF receipt differs from actual '+name)
            result[name]=row
        need(set(txt('native-libraries.sha256').splitlines())=={row['sha256']+'  '+name for name,row in result.items()},'Native hash list mismatch')
    pin['godot_sha256']=result[GODOT]['sha256']
    return dict(status='PASS',pin=pin,libraries=result,scope='Exact experimental release source/artifact and static ELF evidence; no runtime or store certification')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ('run','artifacts','native','evidence'):p.add_argument(arg,type=Path)
    a=p.parse_args();print(json.dumps(verify(json.loads(a.run.read_text()),json.loads(a.artifacts.read_text()),a.native,a.evidence),indent=2))


if __name__=='__main__':main()
