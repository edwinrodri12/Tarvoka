#!/usr/bin/env python3
"""Reject altered copies of genuine expanded evidence; keep input archives intact."""
import argparse
import json
from pathlib import Path
import tempfile
import zipfile
from verify_ost43_native_evidence import digest
from verify_ost43_expanded_evidence import verify_expanded


def run(repo, native, loudness, source, native_sha, loudness_sha):
    verify_expanded(repo,native,loudness,source,native_sha,loudness_sha,'composed')
    def reject(n, nh, expected, mode='composed'):
        try:
            verify_expanded(repo,n,loudness,source,nh,loudness_sha,mode)
        except (ValueError, KeyError) as exc:
            if expected not in str(exc):
                raise RuntimeError(f'Expected {expected!r}, got {exc!r}') from exc
        else:
            raise RuntimeError('Accepted corrupted evidence: '+expected)
    reject(native,'0'*64,'Archive digest mismatch')
    reject(native,native_sha,'ost43-safe-geometry/source_commit.txt','safe-geometry')
    with tempfile.TemporaryDirectory() as td:
        copy=Path(td)/'mutated.zip'
        def mutate(member, transform, expected):
            with zipfile.ZipFile(native) as src, zipfile.ZipFile(copy,'w',compression=zipfile.ZIP_DEFLATED) as dst:
                for item in src.infolist():
                    data=src.read(item)
                    dst.writestr(item,transform(data) if item.filename==member else data)
            reject(copy,digest(copy.read_bytes()),expected)
        def change(data, fn):
            obj=json.loads(data); fn(obj); return json.dumps(obj).encode()
        member='ost43-campaign-routes/routes.json'
        mutate(member,lambda b:change(b,lambda d:d.update(source_commit='0'*40)),'Campaign source/check count mismatch')
        mutate(member,lambda b:change(b,lambda d:d.update(checks=727)),'Campaign source/check count mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'].pop()),'Campaign chapter inventory mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'][0].update(track='alianza_norte')),'Campaign route mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'][0].update(scene='res://scenes/Main.tscn')),'Campaign route mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'][0].update(loop=False)),'Campaign loop mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'][0].update(duration=2.0)),'Campaign duration mismatch')
        mutate(member,lambda b:change(b,lambda d:d['routes'][0].update(gain_db=0.0)),'Campaign gain mismatch')
        mutate('ost43-composed/test_ost43_prologue_route_races.log',lambda b:b.replace(b'checks=17 failures=0',b'checks=16 failures=0'),'Prologue check count mismatch')
        mutate('ost43-composed/suite-results.tsv',lambda b:b+b'test_ost43\t0\tPASS\n','Suite receipt mismatch')
    print('PASS expanded evidence mutation tests: 12 corruptions rejected')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for key in ('repo','native','loudness'):
        p.add_argument(key,type=Path)
    p.add_argument('--source',required=True); p.add_argument('--native-sha',required=True); p.add_argument('--loudness-sha',required=True)
    a=p.parse_args(); run(a.repo,a.native,a.loudness,a.source,a.native_sha,a.loudness_sha)
