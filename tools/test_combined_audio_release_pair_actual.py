#!/usr/bin/env python3
"""Replay archived real APKs; alter receipts only in an isolated copy."""
import argparse
import json
import shutil
import tempfile
from pathlib import Path
from audit_combined_audio_release_pair import audit, checksums, music_identity
from audit_native_audio_pcm import sha


def run(root, evidence, source, reference):
    with tempfile.TemporaryDirectory() as temp:
        work=Path(temp); copy=work/'evidence'; shutil.copytree(evidence,copy)
        out=work/'report.json'; before={p:sha(p.read_bytes()) for p in root.rglob('*') if p.is_file()}
        result=audit(root,copy,source,reference,out)
        assert result['status']=='PASS_INDEPENDENT_PACKAGE_REPLAY_ONLY' and not result['release_approved']
        cases=[('x86_64-music-pack.json','apk digest',lambda d:d.update(apk_sha256='0'*64),'audio receipt not bound'),
               ('x86_64-music-pack.json','music identity',lambda d:d['resources']['attack.wav'].update(pcm_sha256='0'*64),'pinned original music identity'),
               ('x86_64-sfx-pack.json','SFX container',lambda d:next(iter(d['resources'].values())).update(sha256='0'*64),'SFX container receipt differs')]
        for name,label,mutate,reason in cases:
            path=copy/name; original=path.read_bytes(); data=json.loads(original); mutate(data); path.write_text(json.dumps(data))
            try:
                audit(root,copy,source,reference,out)
            except ValueError as error:
                assert reason in str(error), (label,error)
            else:
                raise AssertionError('accepted '+label)
            finally:
                path.write_bytes(original)
        for name,bad,reason in [('source-commit.txt','0'*40,'wrong evidence source'),('main.log','Unified actual Main: checks=47 failures=1\n','missing actual Main regression'),('arm64-v8a-signature.txt','not a certificate','missing QA signature receipt')]:
            path=copy/name; original=path.read_bytes(); path.write_text(bad)
            try:
                audit(root,copy,source,reference,out)
            except ValueError as error:
                assert reason in str(error), (name,error)
            else:
                raise AssertionError('accepted '+name)
            finally:
                path.write_bytes(original)
        assert before=={p:sha(p.read_bytes()) for p in root.rglob('*') if p.is_file()}
    print('PASS independent real pair replay: 1 valid, 6 altered receipts rejected; original packages unchanged')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('root',type=Path); p.add_argument('evidence',type=Path); p.add_argument('--source',required=True); p.add_argument('--reference',type=Path,required=True); a=p.parse_args()
    run(a.root,a.evidence,a.source,json.loads(a.reference.read_text()))
