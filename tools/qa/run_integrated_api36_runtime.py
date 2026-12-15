#!/usr/bin/env python3
"""Collect/replay exact integrated x86 lab only. Never physical/release approval.

Requires metadata obtained from authenticated GitHub Actions API. The legacy
checkout supplies geometry/focus primitives only, never old APK admission.
"""
import argparse
import json
from pathlib import Path
import tempfile
from PIL import Image
import admit_integrated_api36_runtime as gate
import validate_api36_lab_prerequisite as upstream
import admit_3d_api36_runtime as geometry
import active_command_guard as command
import active_lifecycle_contract as contract
import collect_android_3d_active as active
import collect_android_3d_calibration as pending
import audit_3d_runtime_calibration as pending_replay
import android_3d_metrics as metrics

REFS={'active':'battle-reference.json','pending':'pending-reference.json'}


def prepare_reference(folder,admitted,trial):
    name=REFS[trial]
    raw=(folder/name).read_bytes()
    ref=geometry.reference(raw,trial,admitted['payload_sha256'][name])
    layout=upstream.parse((folder/'reference-layout.json').read_bytes())
    gate.need(layout==geometry.LAYOUT,'Wrong reference layout')
    if trial=='pending':
        return ref,None
    contract.check_reference(ref)
    templates={}
    for tag in command.TAGS:
        name='desktop-3d-calibration/'+tag+'.png'
        path=folder/name
        gate.need(upstream.file_sha(path)==admitted['payload_sha256'][name],'Calibration template changed: '+tag)
        with Image.open(path) as im:
            gate.need(im.format=='PNG' and im.size==(1520,720),'Wrong template dimensions: '+tag)
            templates[tag]=im.convert('RGB').resize((2280,1080),Image.Resampling.BILINEAR)
    return ref,command.CommandGuard(templates,ref)


def execute(mode,trial,folder,out,admitted,legacy):
    ref,guard=prepare_reference(folder,admitted,trial)
    if mode=='replay':
        if trial=='active':
            return active.replay(out,admitted,ref,guard,legacy,require_metrics=True)
        return pending_replay.replay(out,admitted,ref,legacy,require_metrics=True)
    out.mkdir(parents=True,exist_ok=False)
    pending.write_json(out/'admission.json',admitted)
    apk=folder/gate.APK
    gate.need(upstream.file_sha(apk)==admitted['apk_sha256'],'Lab APK changed after admission')
    device=active.ActiveDevice(out,apk,legacy,guard,ref) if trial=='active' else pending.Device(out,apk,legacy)
    device.setup()
    device.metrics=metrics.Probe(out,device.qa.adb,device.qa.pid)
    result=contract.run(device,ref) if trial=='active' else pending.run_sequence(device,ref)
    result['metrics_sha256']=upstream.file_sha(out/'metrics/samples.json')
    result.update(apk_sha256=admitted['apk_sha256'],reference_sha256=admitted['payload_sha256'][REFS[trial]])
    pending.write_json(out/('active-calibration-receipt.json' if trial=='active' else 'calibration-receipt.json'),result)
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('mode',choices=('collect','replay'))
    p.add_argument('trial',choices=tuple(REFS))
    for name in ('run','jobs','artifacts','archive','legacy-root','out','expected-admission'):
        p.add_argument('--'+name,type=Path,required=True)
    p.add_argument('--build-run',type=int,required=True)
    p.add_argument('--build-head',required=True)
    a=p.parse_args()
    try:
        with tempfile.TemporaryDirectory(prefix='tarvoka-integrated-api36-') as tmp:
            folder=Path(tmp)/'verified'
            admitted=gate.admit(upstream.parse(a.run.read_bytes()),upstream.parse(a.jobs.read_bytes()),upstream.parse(a.artifacts.read_bytes()),a.archive,folder,a.build_run,a.build_head)
            gate.need(admitted==upstream.parse(a.expected_admission.read_bytes()),'Admission changed after authenticated preflight')
            legacy=pending.load_legacy(a.legacy_root)
            result=execute(a.mode,a.trial,folder,a.out,admitted,legacy)
    except (OSError,ValueError,KeyError,TypeError) as error:
        p.exit(1,'FAIL integrated API36 runtime: '+str(error)+'\n')
    print(json.dumps(result,indent=2,sort_keys=True))

if __name__=='__main__':
    main()
