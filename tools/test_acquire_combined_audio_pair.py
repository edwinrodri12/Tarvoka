#!/usr/bin/env python3
import hashlib
import json
import tempfile
import zipfile
from pathlib import Path
from acquire_combined_audio_pair import BRANCH, NAMES, WORKFLOW, extract, read_launch, validate_run, validate_artifact


def reject(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError('invalid immutable acquisition accepted')


def run():
    launch={'source_commit':'a'*40,'run_id':123,'artifacts':{k:{'id':i,'zip_sha256':'b'*64} for i,k in enumerate(NAMES,1)}}
    run={'id':123,'head_sha':'a'*40,'head_branch':BRANCH,'name':WORKFLOW,'status':'completed','conclusion':'success'}
    artifact={'id':1,'name':NAMES['x86_64'],'expired':False,'digest':'sha256:'+'b'*64,'workflow_run':{'id':123,'head_sha':'a'*40}}
    with tempfile.TemporaryDirectory() as d:
        root=Path(d); p=root/'launch.json'; p.write_text(json.dumps(launch)); assert read_launch(p)==launch
        validate_run(launch,run); validate_artifact(launch,'x86_64',artifact)
        for changed in ({'conclusion':'failure'},{'head_sha':'0'*40},{'head_branch':'main'}): reject(lambda:validate_run(launch,{**run,**changed}))
        for changed in ({'name':'diagnostic-not-approved'},{'expired':True},{'digest':'sha256:'+'0'*64},{'workflow_run':{'id':999,'head_sha':'a'*40}}): reject(lambda:validate_artifact(launch,'x86_64',{**artifact,**changed}))
        archive=root/'apk.zip'; apk='TARVOKA-combined-audio-x86_64.apk'; rows={apk:b'APK',apk+'.idsig':b'sidecar','apk.sha256':b'hash','source-commit.txt':b'sha','source.sha256':b'source'}
        def write(data):
            with zipfile.ZipFile(archive,'w') as z:
                for n,b in data.items(): z.writestr(n,b)
            return hashlib.sha256(archive.read_bytes()).hexdigest()
        digest=write(rows); extract(archive,root/'good','x86_64',digest); assert (root/'good'/apk).read_bytes()==b'APK'
        reject(lambda:extract(archive,root/'wronghash','x86_64','0'*64))
        for i,changed in enumerate(({**rows,'../unsafe':b'x'},{**rows,'other.apk':b'x'},{k:v for k,v in rows.items() if k!=apk})):
            digest=write(changed); reject(lambda:extract(archive,root/f'bad{i}','x86_64',digest))
    print('PASS immutable acquisition: 4 valid checks, 11 rejections')


if __name__=='__main__':
    run()
