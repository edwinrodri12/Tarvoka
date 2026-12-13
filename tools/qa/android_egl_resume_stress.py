#!/usr/bin/env python3
"""QA-only repeated active-battle resume after the exact canonical schema-6 run.

No engine or APK change, retry, dialog dismissal, or input beyond Home/launch.
Additional cycles live outside canonical evidence; a failure remains a failure.
"""
import argparse
import hashlib
import importlib
import json
from pathlib import Path
import re
import subprocess
import sys
import time


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def save_json(path, value):
    path.write_text(json.dumps(value, indent=2)+'\n')


def verify_saves(qa, expected, target=None):
    for slot, raw in expected.items():
        actual = qa.snapshot(slot)
        if target is not None:
            (target/('auto.json' if slot == qa.AUTO else 'manual.json')).write_bytes(actual)
        require(actual == raw, 'Committed save changed during stress: '+slot)


def foreground(qa, pid, path, component):
    sample = qa.focus(pid, path)
    require(qa.foreground_component(sample['activities'],sample['windows']) == component,
            'Stress foreground component changed')


def stress(qa, canonical, out, cycles, pause=time.sleep):
    require(type(cycles) is int and 1 <= cycles <= 10, 'Stress cycles must be 1..10')
    canonical, out = Path(canonical), Path(out)
    out.mkdir(parents=True, exist_ok=False)
    summary = dict(schema=1,status='FAIL',requested_cycles=cycles,completed_cycles=0,cycles=[],
                   scope='Extra same-process normal-network active-battle resumes; emulator only')
    try:
        receipt = json.loads((canonical/'active-battle-receipt.json').read_text())
        require(isinstance(receipt,dict) and type(receipt.get('schema')) is int and receipt['schema'] == 6 and receipt.get('status') == 'PASS'
                and receipt.get('physical_phone') is False and receipt.get('network') == {'mode':'normal','snapshots':{}},
                'Canonical normal runtime must pass before stress')
        pid = receipt['cold_pid']
        require(re.fullmatch(r'[1-9][0-9]*',pid) and pid != receipt['original_pid'], 'Invalid canonical cold PID')
        component = (canonical/'launcher.txt').read_text().strip()
        require(component.startswith(qa.PKG+'/'), 'Invalid canonical component')
        auto, manual = canonical/'third-auto.json',canonical/'first-manual.json'
        require(sha(auto) == receipt['saves']['third'] and sha(manual) == receipt['saves']['manual'], 'Canonical save hash mismatch')
        expected = {qa.AUTO:auto.read_bytes(),qa.MANUAL:manual.read_bytes()}
        reference = canonical/'battle-third.png'
        require(qa.pid() == pid, 'Canonical process not retained')
        verify_saves(qa,expected)
        summary.update(pid=pid,component=component,canonical_receipt_sha256=sha(canonical/'active-battle-receipt.json'),
                       reference_sha256=sha(reference),auto_sha256=sha(auto),manual_sha256=sha(manual))
        save_json(out/'stress-summary.json',summary)
        for i in range(1,cycles+1):
            summary['current_cycle'] = i
            cycle = out/f'cycle-{i:02d}'; cycle.mkdir()
            foreground(qa,pid,cycle/'focus-before-home.json',component)
            qa.adb('shell','input','keyevent','KEYCODE_HOME')
            pause(3)
            activities = qa.string('shell','dumpsys','activity','activities')
            (cycle/'background-activities.txt').write_text(activities)
            qa.background_component(activities)
            observed = qa.pid(); (cycle/'background-pid.txt').write_text(observed+'\n')
            require(observed == pid, 'Stress background changed process')
            launch = qa.string('shell','am','start','-W','-n',component)
            (cycle/'resume-launch.txt').write_text(launch+'\n')
            require('Status: ok' in launch.splitlines(), 'Stress launch failed')
            pause(3)
            observed = qa.pid(); (cycle/'resume-pid.txt').write_text(observed+'\n')
            require(observed == pid, 'Stress resume changed process')
            recovered = qa.await_frame(cycle,'battle-resumed',pid,reference,False)
            foreground(qa,pid,cycle/'focus-final.json',component)
            verify_saves(qa,expected,cycle)
            require(qa.pid() == pid, 'Stress checkpoint changed process')
            trace = json.loads((cycle/'battle-resumed-trace.json').read_text())
            item = dict(schema=1,status='PASS',cycle=i,pid=pid,attempts=len(trace),
                        reference_sha256=sha(reference),recovered_sha256=sha(recovered),
                        auto_sha256=sha(cycle/'auto.json'),manual_sha256=sha(cycle/'manual.json'),
                        focus={p.name:sha(p) for p in sorted(cycle.glob('focus-*.json'))},
                        trace_sha256=sha(cycle/'battle-resumed-trace.json'),
                        background_sha256=sha(cycle/'background-activities.txt'),launch_sha256=sha(cycle/'resume-launch.txt'))
            save_json(cycle/'cycle.json',item)
            summary['cycles'].append(dict(cycle=i,receipt_sha256=sha(cycle/'cycle.json')))
            summary['completed_cycles'] = i
            save_json(out/'stress-summary.json',summary)
        foreground(qa,pid,out/'focus-final.json',component)
        verify_saves(qa,expected)
        events = qa.string('logcat','-d','-b','events','-v','brief')
        (out/'events.txt').write_text(events)
        log = qa.string('logcat','-d','-v','brief')
        (out/'final-logcat.txt').write_text(log)
        require(not any(qa.PKG in line and re.search(r'am_crash|am_anr',line) for line in events.splitlines()), 'Stress game crash or ANR')
        require(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION',log), 'Stress runtime error')
        require(qa.pid() == pid, 'Stress final process changed')
        summary.update(status='PASS',terminal={n:sha(out/n) for n in ('focus-final.json','events.txt','final-logcat.txt')})
        summary.pop('current_cycle',None)
        return summary
    except Exception as exc:
        summary['error'] = type(exc).__name__+': '+str(exc)
        raise
    finally:
        # Keep failure context without turning a failed or incomplete cycle green.
        for name,args in (('events.txt',('logcat','-d','-b','events','-v','brief')),
                          ('final-logcat.txt',('logcat','-d','-v','brief'))):
            if not (out/name).exists():
                try:
                    (out/name).write_text(qa.string(*args))
                except Exception as exc:
                    summary.setdefault('diagnostic_errors',{})[name] = str(exc)
        save_json(out/'stress-summary.json',summary)


def execute(qa, apk, reference, out, cycles):
    require(type(cycles) is int and 1 <= cycles <= 10, 'Stress cycles must be 1..10')
    out = Path(out); out.mkdir(parents=True,exist_ok=False)
    report = dict(schema=1,status='FAIL',phase='canonical',apk_sha256=sha(apk),requested_cycles=cycles)
    try:
        qa.run(apk,reference,out/'android',network_mode='normal')
        report['phase'] = 'stress'
        result = stress(qa,out/'android',out/'stress',cycles)
        report.update(status='PASS',phase='complete',completed_cycles=result['completed_cycles'],
                      stress_sha256=sha(out/'stress/stress-summary.json'))
        return report
    except Exception as exc:
        report['error'] = type(exc).__name__+': '+str(exc)
        raise
    finally:
        save_json(out/'experiment.json',report)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk',type=Path); p.add_argument('reference',type=Path); p.add_argument('out',type=Path)
    p.add_argument('--source-root',type=Path,required=True); p.add_argument('--checkout',required=True)
    p.add_argument('--manifest',type=Path,required=True); p.add_argument('--cycles',type=int,default=5)
    args = p.parse_args()
    try:
        require(1 <= args.cycles <= 10,'Stress cycles must be 1..10')
        root = args.source_root.resolve(); tools = root/'tools/qa'
        def git(*parts):
            return subprocess.check_output(['git','-C',str(root),*parts],text=True).strip()
        require(re.fullmatch(r'[0-9a-f]{40}',args.checkout) and git('rev-parse','HEAD') == args.checkout
                and not git('status','--porcelain','--untracked-files=all'), 'Wrong or dirty source checkout')
        subprocess.run([sys.executable,'-B',str(tools/'android_source_manifest.py'),'verify',str(args.manifest.resolve()),'--root',str(root)],check=True)
        sys.dont_write_bytecode = True
        sys.path.insert(0,str(tools))
        qa = importlib.import_module('android_active_battle_lifecycle')
        require(Path(qa.__file__).resolve() == tools/'android_active_battle_lifecycle.py','Wrong runtime harness import')
        print(json.dumps(execute(qa,args.apk.resolve(),args.reference.resolve(),args.out.resolve(),args.cycles),indent=2))
    except (ValueError,OSError,TypeError,KeyError,RuntimeError,subprocess.SubprocessError) as exc:
        p.exit(1,'Android EGL stress failed: '+str(exc)+'\n')


if __name__ == '__main__':
    main()
