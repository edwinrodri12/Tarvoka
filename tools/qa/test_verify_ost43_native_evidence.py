#!/usr/bin/env python3
"""Corrupt a copy of real evidence; never modify canonical input archives."""
import argparse
import json
from pathlib import Path
import tempfile
import zipfile
from verify_ost43_native_evidence import verify, digest


def run(repo, native, loudness, source, native_sha, loudness_sha):
    verify(repo,native,loudness,source,native_sha,loudness_sha)
    def reject(n,l,s,nh,lh,expected):
        try:
            verify(repo,n,l,s,nh,lh)
        except ValueError as exc:
            if expected not in str(exc):
                raise RuntimeError(f'Expected {expected!r}, got {exc!r}') from exc
        else:
            raise RuntimeError('Accepted corrupted evidence: '+expected)
    reject(native,loudness,source,'0'*64,loudness_sha,'Archive digest mismatch')
    reject(native,loudness,'0'*40,native_sha,loudness_sha,'Evidence source mismatch')
    with tempfile.TemporaryDirectory() as td:
        tmp=Path(td)/'mutated.zip'
        def mutate(which,member,transform,expected):
            original=native if which=='native' else loudness
            with zipfile.ZipFile(original) as src, zipfile.ZipFile(tmp,'w',compression=zipfile.ZIP_DEFLATED) as dst:
                for info in src.infolist():
                    data=src.read(info)
                    dst.writestr(info,transform(data) if info.filename==member else data)
            new_sha=digest(tmp.read_bytes())
            reject(tmp if which=='native' else native,tmp if which=='loudness' else loudness,source,new_sha if which=='native' else native_sha,new_sha if which=='loudness' else loudness_sha,expected)
        def json_change(data,fn):
            obj=json.loads(data); fn(obj); return json.dumps(obj).encode()
        root='ost43-composed/'
        mutate('native',root+'suite-results.tsv',lambda b:b.replace(b'\t0\tPASS',b'\t1\tFAIL',1),'Suite receipt mismatch')
        mutate('native',root+'test_ost43.log',lambda b:b+b'\nERROR: injected\n','Native suite log mismatch')
        mutate('native',root+'master-receipt.json',lambda b:json_change(b,lambda d:d['tracks'][0].update(sha256='0'*64)),'Track identity mismatch')
        mutate('loudness','receipt.json',lambda b:json_change(b,lambda d:d['tracks'][0].update(lufs=-20)),'Track gain/loudness mismatch')
        mutate('loudness','receipt.json',lambda b:json_change(b,lambda d:d.update(max_deviation_lufs=0.0)),'Loudness summary mismatch')
        def edit_payload(data,prefix,fn):
            lines=data.decode().splitlines()
            for i,line in enumerate(lines):
                if line.startswith(prefix):
                    obj=json.loads(line[len(prefix):]); fn(obj); lines[i]=prefix+json.dumps(obj)
                    return ('\n'.join(lines)+'\n').encode()
            raise RuntimeError('Missing payload in test input')
        mutate('native',root+'test_ost43_playback_catalog.log',lambda b:edit_payload(b,'CATALOG PCM RECEIPT: ',lambda d:d[0].update(finished_delta=2)),'Natural loop/end mismatch')
        mutate('native',root+'test_ost43_native_mix.log',lambda b:edit_payload(b,'PCM RECEIPT: ',lambda d:d['master_muted'].update(peak=0.1)),'PCM audibility mismatch')
        mutate('native',root+'test_ost43_lifecycle.log',lambda b:edit_payload(b,'LIFECYCLE RECEIPT: ',lambda d:d['cycles'].pop()),'Lifecycle cycle inventory')
        mutate('native','a03-v1/bottom.png',lambda b:b[:-1]+bytes([b[-1]^1]),'A03 frame hash mismatch')
    print('PASS native evidence mutation tests: 11 corruptions rejected')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for key in ('repo','native','loudness'):
        p.add_argument(key,type=Path)
    p.add_argument('--source',required=True); p.add_argument('--native-sha',required=True); p.add_argument('--loudness-sha',required=True)
    a=p.parse_args(); run(a.repo,a.native,a.loudness,a.source,a.native_sha,a.loudness_sha)
