#!/usr/bin/env python3
"""Acquire only named immutable artifacts from a successful exact dual-ABI build."""
import hashlib
import json
import os
import re
import stat
import subprocess
import zipfile
from pathlib import Path, PurePosixPath

BASE='repos/edwinrodri12/Tarvoka/actions'
WORKFLOW='TARVOKA combined naval audio native game and dual ABI immutable APK'
BRANCH='qa/sfx-web-reconcile-20261214'
NAMES={'x86_64':'tarvoka-combined-audio-x86_64-immutable','arm64-v8a':'tarvoka-combined-audio-arm64-v8a-immutable','evidence':'tarvoka-combined-dual-abi-evidence'}


def need(ok,message):
    if not ok:
        raise ValueError(message)


def read_launch(path):
    launch=json.loads(path.read_text())
    need(set(launch)=={'source_commit','run_id','artifacts'},'invalid launch schema')
    need(re.fullmatch('[0-9a-f]{40}',launch['source_commit']) is not None,'invalid source SHA')
    need(type(launch['run_id']) is int and launch['run_id']>0,'invalid run ID')
    rows=launch['artifacts']; need(set(rows)==set(NAMES),'incomplete artifact set')
    ids=[]
    for key,row in rows.items():
        need(set(row)=={'id','zip_sha256'} and type(row['id']) is int and row['id']>0 and re.fullmatch('[0-9a-f]{64}',row['zip_sha256']) is not None,'invalid artifact identity: '+key)
        ids.append(row['id'])
    need(len(set(ids))==3,'duplicate artifact ID')
    return launch


def validate_run(launch,run):
    need(run['id']==launch['run_id'] and run['head_sha']==launch['source_commit'] and run['head_branch']==BRANCH and run['name']==WORKFLOW and run['status']=='completed' and run['conclusion']=='success','dual ABI source run not successful/exact')


def validate_artifact(launch,key,artifact):
    row=launch['artifacts'][key]
    need(artifact['id']==row['id'] and artifact['name']==NAMES[key] and artifact['expired'] is False and artifact['digest']=='sha256:'+row['zip_sha256'],'artifact identity differs: '+key)
    need(artifact['workflow_run']['id']==launch['run_id'] and artifact['workflow_run']['head_sha']==launch['source_commit'],'artifact source run differs: '+key)


def extract(archive,folder,key,digest):
    need(hashlib.sha256(archive.read_bytes()).hexdigest()==digest,'artifact archive SHA mismatch')
    with zipfile.ZipFile(archive) as z:
        names=z.namelist(); need(len(names)==len(set(names)) and z.testzip() is None,'invalid artifact ZIP')
        need(all(not PurePosixPath(n).is_absolute() and '..' not in PurePosixPath(n).parts and '\\' not in n and '/' not in n and not stat.S_ISLNK(z.getinfo(n).external_attr>>16) for n in names),'unexpected archive member path')
        if key!='evidence':
            name=f'TARVOKA-combined-audio-{key}.apk'; required={name,'apk.sha256','source-commit.txt','source.sha256'}
            need(required<=set(names)<=required|{name+'.idsig'},'invalid immutable APK members')
        else:
            need({'source-commit.txt','source.sha256','main.log','detached.log','cross-abi.json'}<=set(names),'incomplete build evidence')
            need(all(re.fullmatch('[A-Za-z0-9_.-]+',n) is not None for n in names),'invalid evidence filename')
        folder.mkdir(parents=True,exist_ok=False)
        for n in names:
            (folder/n).write_bytes(z.read(n))


def api(path):
    return json.loads(subprocess.check_output(['gh','api',BASE+path]))


def main():
    launch=read_launch(Path('qa/combined-audio-release-pair-launch.json'))
    validate_run(launch,api('/runs/'+str(launch['run_id'])))
    root=Path('inputs'); root.mkdir(exist_ok=False)
    for key,row in launch['artifacts'].items():
        validate_artifact(launch,key,api('/artifacts/'+str(row['id'])))
        archive=root/(key+'.zip')
        with archive.open('wb') as out:
            subprocess.run(['gh','api',BASE+'/artifacts/'+str(row['id'])+'/zip'],stdout=out,check=True)
        extract(archive,root/('evidence' if key=='evidence' else 'packages/'+key),key,row['zip_sha256'])
    if 'GITHUB_OUTPUT' in os.environ:
        with open(os.environ['GITHUB_OUTPUT'],'a') as f:
            f.write('source='+launch['source_commit']+'\n')
    print('PASS exact successful dual ABI artifact acquisition')


if __name__=='__main__':
    main()
