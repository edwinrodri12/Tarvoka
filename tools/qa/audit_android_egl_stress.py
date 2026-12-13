#!/usr/bin/env python3
"""Verify complete matched repeated-resume archives with the exact native QA auditor.

A passed archive proves sampled consistency, not continuous focus, signatures,
causal benefit or physical-device reliability. Failed trials never pass here.
"""
import argparse
from contextlib import ExitStack
import importlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from zipfile import BadZipFile

from audit_android_current_egl import (APK, COMMON, MATCHED, AUDITOR, prepare,
    verified_zip, verify_source, strict_json, require, read, sha, safe_name)

STAGE = 'battle-resumed'
TERMINAL = {'focus-final.json', 'events.txt', 'final-logcat.txt'}


def hash_file(path):
    return sha(path.read_bytes())


def obj(path):
    value = strict_json(path.read_bytes())
    require(isinstance(value, dict), 'Expected JSON object: '+str(path))
    return value


def same_fields(value, expected, label):
    require(isinstance(value, dict) and all(value.get(k) == v for k,v in expected.items()), label)


class CanonicalView:
    """Read-only projection of nested canonical evidence; no ZIP modification."""
    def __init__(self, archive):
        self.archive = archive
        self.mapping = {name:name for name in COMMON + MATCHED + ('variant.txt','exit-code.txt')}
        self.mapping.update({n.removeprefix('runtime/'):n for n in archive.namelist()
                             if n.startswith('runtime/android/')})

    def namelist(self):
        return list(self.mapping)

    def getinfo(self, name):
        return self.archive.getinfo(self.mapping[name])

    def read(self, entry):
        return self.archive.read(entry)


def foreground(native, path, pid, component):
    sample = obj(path)
    native.focus_proof.validate(sample,pid,native.qa.PKG)
    require(native.foreground_component(sample['activities'],sample['windows']) == component,
            'Stress foreground component changed: '+path.name)


def verify_cycles(native, canonical, stress, experiment, binding, expected_cycles):
    require(type(expected_cycles) is int and 1 <= expected_cycles <= 10, 'Invalid expected cycle count')
    receipt = obj(canonical/'active-battle-receipt.json')
    pid = receipt['cold_pid']
    component = (canonical/'launcher.txt').read_text().strip()
    ref = canonical/'battle-third.png'
    auto, manual = canonical/'third-auto.json', canonical/'first-manual.json'
    baseline = dict(reference_sha256=hash_file(ref),auto_sha256=hash_file(auto),manual_sha256=hash_file(manual))
    same_fields(receipt,dict(schema=6,status='PASS',physical_phone=False,apk_sha256=binding['variant_sha256'],
                  network={'mode':'normal','snapshots':{}}), 'Canonical runtime identity mismatch')
    require(re.fullmatch(r'[1-9][0-9]*',pid) and pid != receipt['original_pid'], 'Invalid stress PID')
    require(baseline['auto_sha256'] == receipt['saves']['third'] and baseline['manual_sha256'] == receipt['saves']['manual'],
            'Canonical saves disagree')
    summary_path = stress/'stress-summary.json'
    summary = obj(summary_path)
    same_fields(experiment,dict(schema=1,status='PASS',phase='complete',apk_sha256=binding['variant_sha256'],
                   requested_cycles=expected_cycles,completed_cycles=expected_cycles,stress_sha256=hash_file(summary_path)),
                'Experiment incomplete or mismatched')
    same_fields(summary,dict(schema=1,status='PASS',pid=pid,component=component,requested_cycles=expected_cycles,
                 completed_cycles=expected_cycles,canonical_receipt_sha256=hash_file(canonical/'active-battle-receipt.json'),
                 **baseline), 'Stress summary incomplete or mismatched')
    require(type(receipt['schema']) is int and type(summary['schema']) is int and type(experiment['schema']) is int,
            'Invalid receipt schema type')
    require(type(summary['requested_cycles']) is int and type(summary['completed_cycles']) is int
            and type(experiment['requested_cycles']) is int and type(experiment['completed_cycles']) is int,
            'Invalid cycle count type')
    require(not {'error','diagnostic_errors','current_cycle'}.intersection(summary) and 'error' not in experiment,
            'Failure evidence in completed stress')
    records = summary['cycles']
    require(isinstance(records,list) and len(records)==expected_cycles, 'Missing cycle receipt')
    expected_dirs = {f'cycle-{i:02d}' for i in range(1,expected_cycles+1)}
    require({p.name for p in stress.iterdir()} == expected_dirs | TERMINAL | {'stress-summary.json'}, 'Unexpected stress inventory')
    require(all((stress/n).is_dir() for n in expected_dirs), 'Cycle directory missing')
    reports = []
    for i,record in enumerate(records,1):
        cycle = stress/f'cycle-{i:02d}'; item_path = cycle/'cycle.json'; item = obj(item_path)
        require(record == dict(cycle=i,receipt_sha256=hash_file(item_path)) and type(record['cycle']) is int,
                'Cycle receipt order/digest mismatch')
        same_fields(item,dict(schema=1,status='PASS',cycle=i,pid=pid,**baseline), 'Cycle identity mismatch')
        require(type(item['schema']) is int and type(item['cycle']) is int and type(item['attempts']) is int, 'Invalid cycle integer fields')
        require(hash_file(cycle/'battle-resumed-trace.json')==item['trace_sha256'] and
                hash_file(cycle/'background-activities.txt')==item['background_sha256'] and
                hash_file(cycle/'resume-launch.txt')==item['launch_sha256'], 'Cycle trace/background/launch digest mismatch')
        native.background_component((cycle/'background-activities.txt').read_text())
        require('Status: ok' in (cycle/'resume-launch.txt').read_text().splitlines(), 'Unsuccessful stress launch')
        require(all((cycle/n).read_text().strip()==pid for n in ('background-pid.txt','resume-pid.txt')),
                'Stress PID continuity mismatch')
        frame = native.verified_trace(cycle,STAGE,pid,ref,False,require_hashes=True)
        require(frame['samples']==item['attempts'] and frame['sha256']==item['recovered_sha256'], 'Cycle frame receipt mismatch')
        expected_focus = {'focus-before-home.json':pid,'focus-final.json':pid}
        native.expect_frame_focus(expected_focus,cycle,STAGE,frame['samples'],pid,require_after=True)
        count = native.focus_proof.audit(cycle,item['focus'],expected_focus,native.qa.PKG)
        for name in expected_focus:
            foreground(native,cycle/name,pid,component)
        require((cycle/'auto.json').read_bytes()==auto.read_bytes() and (cycle/'manual.json').read_bytes()==manual.read_bytes(),
                'Stress save bytes changed')
        names = {'cycle.json','auto.json','manual.json','background-activities.txt','background-pid.txt',
                 'resume-launch.txt','resume-pid.txt','battle-resumed-trace.json','battle-resumed.png'} | set(expected_focus) | {
                 f'battle-resumed-attempt-{j:02d}.png' for j in range(1,frame['samples']+1)}
        require({p.name for p in cycle.iterdir()}==names and all(p.is_file() for p in cycle.iterdir()), 'Unexpected cycle file inventory')
        reports.append(dict(cycle=i,attempts=frame['samples'],focus_samples=count,frame_sha256=frame['sha256'],delta=frame['delta']))
    require(summary['terminal']=={n:hash_file(stress/n) for n in TERMINAL}, 'Stress terminal hash mismatch')
    foreground(native,stress/'focus-final.json',pid,component)
    require(not any(native.qa.PKG in l and re.search(r'am_crash|am_anr',l) for l in (stress/'events.txt').read_text().splitlines()),
            'Stress game crash or ANR')
    require(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION',(stress/'final-logcat.txt').read_text()),
            'Stress runtime error')
    return dict(status='PASS',cycles=reports,pid=pid,completed_cycles=len(reports),focus_samples=1+sum(r['focus_samples'] for r in reports),
                save_receipts=2*len(reports),capture_attempts=sum(r['attempts'] for r in reports),**baseline)


def audit(original_path,matched_path,stress_path,digests,checkout,variant,source_root,expected_cycles):
    with ExitStack() as stack:
        original,matched,run = [stack.enter_context(verified_zip(p,h)) for p,h in zip((original_path,matched_path,stress_path),digests,strict=True)]
        target=Path(stack.enter_context(tempfile.TemporaryDirectory(prefix='tarvoka-stress-audit-')))
        binding=prepare(original,matched,CanonicalView(run),target,checkout,variant)
        root,count=verify_source(source_root,checkout,read(original,'main-source.sha256'))
        tools=root/'tools/qa'; sys.dont_write_bytecode=True; sys.path.insert(0,str(tools))
        native=importlib.import_module('audit_android_active_battle')
        require(Path(native.__file__).resolve()==root/AUDITOR,'Wrong native auditor import')
        strict=native.audit(checkout,target/'apk',target/'active','normal',require_terminal=True)
        same_fields(strict,dict(status='PASS',checkout=checkout,apk_sha256=binding['variant_sha256'],reference_sha256=binding['reference_sha256']), 'Canonical audit mismatch')
        require(strict.get('network',{}).get('mode') == 'normal', 'Canonical audit network mismatch')
        stress=target/'stress';stress.mkdir()
        for name in run.namelist():
            if name.startswith('runtime/stress/'):
                rel=name.removeprefix('runtime/stress/')
                require(safe_name(rel),'Unsafe stress member')
                out=stress/rel;out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(read(run,name,32*1024**2))
        result=verify_cycles(native,target/'active/android',stress,strict_json(read(run,'runtime/experiment.json')),binding,expected_cycles)
        verify_source(root,checkout,read(original,'main-source.sha256'))
        return dict(status='PASS',source_manifest_entries=count,**binding,canonical_audit=strict,stress_audit=result,
                    scope='Archived canonical and repeated-resume evidence; not causal or physical-device certification')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('original',type=Path);p.add_argument('matched',type=Path);p.add_argument('stress',type=Path)
    p.add_argument('--sha256',nargs=3,required=True);p.add_argument('--checkout',required=True)
    p.add_argument('--variant',choices=('control','patched'),required=True);p.add_argument('--source-root',type=Path,required=True)
    p.add_argument('--cycles',type=int,required=True)
    a=p.parse_args()
    try:
        print(json.dumps(audit(a.original,a.matched,a.stress,a.sha256,a.checkout,a.variant,a.source_root,a.cycles),indent=2))
    except (ValueError,TypeError,KeyError,OSError,BadZipFile,RuntimeError,AttributeError,subprocess.SubprocessError) as exc:
        p.exit(1,'EGL repeated archive audit failed: '+str(exc)+'\n')


if __name__=='__main__':
    main()
