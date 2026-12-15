#!/usr/bin/env python3
"""Verify full measured candidate evidence and the pinned historical tactics.

The caller authenticates the full ZIP and independently verifies the focused
artifact (see verify_focused_3d_receipts.py). Do not treat a producer's embedded
focused receipt alone as evidence. This never certifies Android runtime.
"""
import argparse
import json
from pathlib import Path
import re

import qa_evidence_types as evidence
import verify_3d_back_archive as back
from verify_combined_qa_archive import Archive, need, sha
import verify_focused_3d_receipts as focused

SOURCE=focused.SOURCE
TREE=focused.TREE
COUNT=2152  # baseline 2149 plus regression GDScript and two Python files
EXTRA={'test_android_3d_safe_receipt_identity':re.escape(focused.TESTS['test_android_3d_safe_receipt_identity'])}
BASELINES={
    'active':('battle-reference.json','1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5'),
    'pending':('pending-reference.json','bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2'),
}


def tactics(raw, historical):
    current,old=map(evidence.parse,(raw,historical))
    need(isinstance(current,dict) and isinstance(old,dict) and current.get('battle_view')=='3d' and 'battle_view' not in old,'Wrong historical/current reference scope')
    need(set(current['points'])==set(old['points']),'Tactical input roster changed')
    def states(r):return {k:v for k,v in r.items() if k not in ('points','battle_view')}
    need(evidence.same(states(current),states(old)),'Historical tactical state or value type changed')


def verify(path, *, harness, focused_proof, baseline_dir, source=SOURCE, tree=TREE, count=COUNT):
    need(focused_proof.get('status')=='FOCUSED_NATIVE_RECEIPT_EVIDENCE_ONLY' and focused_proof.get('source_commit')==source and focused_proof.get('source_tree')==tree and focused_proof.get('run_id')==focused.RUN and focused_proof.get('harness_commit')==focused.HEAD and evidence.same(focused_proof.get('suites'),5),'Wrong independently verified focused identity')
    need(all(focused_proof.get(k) is False for k in ('runtime_approved','visual_approved','physical_device_approved','production_approved')),'Unsupported focused approval')
    result=back.verify(path,harness=harness,source=source,tree=tree,count=count,extra_patterns=EXTRA)
    with Archive(path) as a:
        raw=a.read('focused-proof.json')
        need(evidence.same(evidence.parse(raw),focused_proof),'Embedded focused proof differs from independent verification')
        old_hashes={}
        for kind,(name,digest) in BASELINES.items():
            old=(Path(baseline_dir)/name).read_bytes()
            need(sha(old)==digest,'Wrong retained historical reference: '+name)
            tactics(a.read('android-'+kind+'-3d.json'),old)
            old_hashes[kind]=digest
    result.update(status='PASS_MEASURED_3D_NATIVE_ARCHIVE_CONTENT_ONLY',focused_proof_sha256=sha(raw),historical_reference_sha256=old_hashes,measured_receipt_regression=True)
    return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive',type=Path);p.add_argument('--harness',required=True)
    p.add_argument('--focused-proof',type=Path,required=True);p.add_argument('--baseline-dir',type=Path,required=True);a=p.parse_args()
    print(json.dumps(verify(a.archive,harness=a.harness,focused_proof=evidence.parse(a.focused_proof.read_bytes()),baseline_dir=a.baseline_dir),indent=2,sort_keys=True))
