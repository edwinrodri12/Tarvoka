#!/usr/bin/env python3
"""Single-source native SFX admission: never a Web, device or release approval.
All expected identities must come from trusted Git/Actions records, not the ZIP.
A completed failed run can be inspected but cannot produce a native pass.
"""
import argparse
import json
from pathlib import Path
import re
import zipfile

import audit_sfx_stereo_archive as stereo
import replay_sfx_extended as captures
import replay_sfx_source_archive as source_archive

ENGINE = '4.3.stable.official.77dcf97d8'
ENGINE_SHA256 = '6e100966e49c69a2d4c163673f606eec1bafe54b4c6170eec5a6a2ee50756ddd'
PRE = 'joint-audio-preflight/'
JAVA_SHA256 = '749096688d5b0a81d67fe0ca3705b74b20bb93d64263ec583ac316e488a6826c'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def preflight(z, harness, merged=False):
    def read(name):
        return z.read(PRE + name).decode('utf-8')
    require(read('harness_commit.txt').splitlines() == [harness], 'wrong harness commit')
    require(read('engine-version.txt').splitlines() == [ENGINE] and z.read(captures.PREFIX + 'engine_version.txt').decode().splitlines() == [ENGINE], 'wrong engine version')
    sha = z.read(captures.PREFIX + 'engine.sha256').decode().split()
    require(len(sha) == 2 and sha[0] == ENGINE_SHA256, 'wrong engine executable digest')
    recovery = json.loads(read('recovery.json'))
    require(recovery['transport_verified'] is True and recovery['tracks'] == 43 and recovery['master_list_blob'] == source_archive.MASTER_BLOB and recovery['bundle_sha256'] == '0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6', 'wrong original transport')
    logs = {'harness.log':8, 'final-inventory.log':2, 'pack-audit-test.log':3}
    if merged:
        logs.update({'replay-test.log':5, 'v33-replay-test.log':5})
    for name, count in logs.items():
        log = read(name)
        require(re.search(r'^Ran '+str(count)+r' tests in ',log,re.M) and log.rstrip().endswith('\nOK'), 'unsuccessful preflight: '+name)
    if merged:
        fresh, legacy = read('insets-freshness.log'), read('insets-java.log')
        require('PASS native safe-insets freshness checks=146' in fresh.splitlines() and 'PASS source SHA256 '+JAVA_SHA256 in fresh.splitlines(), 'missing Java freshness proof')
        require(len(re.findall(r'^PASS (?!real plugin source SHA256)',legacy,re.M)) == 8 and 'PASS real plugin source SHA256 '+JAVA_SHA256 in legacy.splitlines(), 'missing legacy Java contracts')
    return {'engine':ENGINE,'engine_sha256':ENGINE_SHA256,'harness':harness,'preflight_groups':sorted(logs),'java_mock_contracts':merged}


def certify(archive, *, sha256, source, tree, harness, plan, plan_blob, run_conclusion, merged=False):
    for key,value,length in [('archive',sha256,64),('source',source,40),('tree',tree,40),('harness',harness,40),('plan',plan_blob,40)]:
        require(re.fullmatch(r'[0-9a-f]{'+str(length)+r'}',value) is not None, 'invalid '+key+' identity')
    require(run_conclusion in ('success','failure'), 'run must be terminal success or failure')
    require(source_archive.git_hash('blob',plan)==plan_blob, 'independent plan blob mismatch')
    provenance = source_archive.replay(archive,sha256,source,tree)
    native = captures.replay(archive,sha256,source,'final-native',plan)
    require(provenance['verified_evidence_files']==native['verified_files'] and provenance['pcm_receipt_identity']==native['pcm_identity'], 'cross-audit identity mismatch')
    channels = stereo.replay(archive)
    require(channels['frames']==native['capture_frames'] and channels['peak']==max(native['capture_peaks'].values()), 'stereo cross-audit differs')
    with zipfile.ZipFile(archive) as z:
        setup = preflight(z,harness,merged)
    require(native['native_pass']==(run_conclusion=='success'), 'CI conclusion contradicts native evidence')
    return {'schema':1,'status':'PASS_EXACT_LINUX_NATIVE_ONLY' if native['native_pass'] else 'DIAGNOSTIC_FAILED_NATIVE','native_pass':native['native_pass'],'run_conclusion':run_conclusion,'source':provenance,'capture':native,'stereo':channels,'preflight':setup,'plan_git_blob':plan_blob,'release_approved':False,'physical_audio_approved':False,'android_approved':False,'web_approved':False}


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    for key in ('sha256','source','tree','harness','plan-blob'):
        p.add_argument('--'+key,required=True)
    p.add_argument('--plan',type=Path,required=True)
    p.add_argument('--run-conclusion',choices=('success','failure'),required=True)
    p.add_argument('--merged',action='store_true',help='require additional API36 and replay preflight logs')
    args=p.parse_args()
    result=certify(args.archive,sha256=args.sha256,source=args.source,tree=args.tree,harness=args.harness,plan=args.plan.read_bytes(),plan_blob=args.plan_blob,run_conclusion=args.run_conclusion,merged=args.merged)
    print(json.dumps(result,indent=2,sort_keys=True))
    raise SystemExit(0 if result['native_pass'] else 1)
