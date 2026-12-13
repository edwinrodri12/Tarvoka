#!/usr/bin/env python3
"""Classify two narrowly defined archived failure signatures, never pass a trial.

The bound ZIP digests are independent inputs. Sampled focus and pixel evidence
cannot establish continuous focus, a driver root cause, or hardware reliability.
Unknown, successful, or insufficient evidence is refused rather than guessed.
"""
import argparse
import io
import json
from pathlib import Path
import re
from zipfile import BadZipFile

from PIL import Image
from audit_android_current_egl import APK, COMMON, MATCHED, read, require, sha, strict_json, verified_zip

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
COMPONENT = PACKAGE+'/com.godot.game.GodotApp'
LAUNCHER = 'com.google.android.apps.nexuslauncher'
VIEWPORT = (2280, 1080)
ACTIVITY = re.compile(r'^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$', re.M)
WINDOW = re.compile(r'^\s*mCurrentFocus\s*=\s*(.*)$', re.M)
COMPONENT_TOKEN = re.compile(r'(?<![\w.])([\w.]+/[\w.$]+)(?![\w.$])')
BLOCKED = re.compile(r'Application Not Responding|Application Error|ImmersiveModeConfirmation|Splash Screen|Starting Window|Keyguard', re.I)


def obj(z, name):
    value = strict_json(read(z, name))
    require(isinstance(value, dict), 'Expected object: '+name)
    return value


def string(z, name):
    return read(z, name).decode('utf-8').strip()


def resumed(raw, component):
    rows = ACTIVITY.findall(raw)
    require(rows and all(COMPONENT_TOKEN.findall(row) == [component] for row in rows), 'Conflicting or missing resumed activity')


def focus(sample, pid):
    require(isinstance(sample, dict) and set(sample) == {'pid','activities','windows'} and
            all(isinstance(v,str) for v in sample.values()) and sample['pid'] == pid, 'Invalid focus sample/PID')
    resumed(sample['activities'], COMPONENT)
    rows = WINDOW.findall(sample['windows'])
    require(len(rows) == 1 and re.fullmatch(r'Window\{[^}]+\}', rows[0]) and not BLOCKED.search(rows[0]) and
            COMPONENT_TOKEN.findall(rows[0]) == [COMPONENT],
            'Blocked or conflicting game focus')


def startup(z):
    evidence = obj(z,'android/startup-preflight.json')
    require(set(evidence) == {'broadcast_idle','samples'} and isinstance(evidence['broadcast_idle'],str) and
            evidence['broadcast_idle'].splitlines()[-1:] == ['All broadcast queues are idle!'], 'Install synchronization missing')
    rows = evidence['samples']
    require(isinstance(rows,list) and 3 <= len(rows) <= 12, 'Invalid startup sample count')
    windows = []
    for row in rows[-3:]:
        require(isinstance(row,dict) and set(row) == {'boot_completed','bootanim','game_pid','windows'} and
                row['boot_completed'] == '1' and row['bootanim'] == 'stopped' and row['game_pid'] == '', 'Startup not stable')
        focus_rows = WINDOW.findall(row['windows'])
        require(len(focus_rows) == 1 and re.fullmatch(r'Window\{[^}]+\}',focus_rows[0]) and not BLOCKED.search(focus_rows[0]) and
                PACKAGE not in focus_rows[0], 'Startup focus obstructed')
        windows.append(focus_rows[0])
    require(len(set(windows)) == 1, 'Startup focus changed')
    return len(rows)


def image_info(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format == 'PNG' and im.size == VIEWPORT, 'Invalid PNG viewport')
        extrema = im.convert('RGB').getextrema()
    return all(pair == (0,0) for pair in extrema)


def reference(z):
    raw = read(z,'battle-reference.json')
    require(string(z,'battle-reference.sha256').split() == [sha(raw),'battle-reference.json'], 'Reference digest mismatch')
    return obj(z,'battle-reference.json')


def no_success(run):
    names = run.namelist()
    require('android/active-battle-receipt.json' not in names and 'android/battle-resumed.png' not in names,
            'Successful runtime or recovered frame present')
    if 'exit-code.txt' in names:
        require(string(run,'exit-code.txt') == '1', 'Expected failed runtime exit code')


def black_resume(original, run, checkout):
    """Recognize the original schema-6 25-rejection, same-PID black failure."""
    no_success(run)
    require(re.fullmatch('[0-9a-f]{40}',checkout) and string(original,'source_commit.txt') == checkout, 'Checkout mismatch')
    for name in COMMON:
        require(read(original,name) == read(run,name), 'Build/runtime receipt mismatch: '+name)
    apk_sha = sha(read(original,APK,1024**3))
    require(string(original,'apk.sha256').split() == [apk_sha,APK], 'Original APK digest mismatch')
    ref = reference(original)
    require(not any(n.startswith(('android/cold-', 'android/battle-second', 'android/battle-third', 'android/resume-auto.json', 'android/resume-manual.json')) for n in run.namelist()), 'Later battle checkpoint present')
    require(string(run,'android/network-mode.txt') == 'normal', 'Expected normal mode')
    require(string(run,'android/launcher.txt') == COMPONENT, 'Unexpected launcher')
    startup_count = startup(run)
    pid = string(run,'android/initial-pid.txt')
    require(re.fullmatch('[1-9][0-9]*',pid) and all(string(run,'android/'+n+'-pid.txt') == pid for n in ('background','resume')),
            'Process continuity mismatch')
    for n in ('initial','resume'):
        require('Status: ok' in string(run,'android/'+n+'-launch.txt').splitlines(), 'Unsuccessful launch')
    require('LaunchState: HOT' in string(run,'android/resume-launch.txt').splitlines(), 'Not a hot resume')
    background = ACTIVITY.findall(string(run,'android/background-activities.txt'))
    components = [COMPONENT_TOKEN.findall(x) for x in background]
    require(components and all(len(c) == 1 and c[0].startswith(LAUNCHER+'/') for c in components) and
            len({c[0] for c in components}) == 1, 'Background launcher not confirmed')
    auto, manual = (read(run,'android/'+name+'.json') for name in ('first-auto','first-manual'))
    require(auto == manual and strict_json(auto) == ref['after_first'], 'Initial committed saves mismatch')
    saved = read(run,'android/battle-saved.png',32*1024**2)
    require(not image_info(saved), 'Pre-background reference already black')
    rows = strict_json(read(run,'android/battle-saved-trace.json'))
    require(isinstance(rows,list) and 2 <= len(rows) <= 25 and all(isinstance(r,dict) for r in rows), 'Invalid saved trace')
    for i,row in enumerate(rows[-2:],len(rows)-1):
        name=f'battle-saved-attempt-{i:02d}.png'; raw=read(run,'android/'+name,32*1024**2)
        require(row.get('file') == name and row.get('pid') == pid and row.get('status') == 'READY' and
                row.get('capture_sha256') == sha(raw) == row.get('evidence',{}).get('sha256') and not image_info(raw), 'Invalid saved accepted capture')
    require(sha(saved) == rows[-1]['capture_sha256'], 'Saved final capture mismatch')
    focus(obj(run,'android/focus-battle-saved-accepted.json'),pid)
    rows = strict_json(read(run,'android/battle-resumed-trace.json'))
    require(isinstance(rows,list) and len(rows) == 25, 'Expected all 25 rejected resume attempts')
    expected_captures, expected_focus, hashes = set(),set(),set()
    for i,row in enumerate(rows,1):
        stem=f'battle-resumed-attempt-{i:02d}'; name=stem+'.png'; raw=read(run,'android/'+name,32*1024**2)
        require(isinstance(row,dict) and row.get('file') == name and row.get('pid') == pid and row.get('status') == 'REJECT' and
                row.get('capture_sha256') == sha(raw) and isinstance(row.get('reason'),str) and row['reason'].strip() and
                not {'evidence','delta','hud_clear'}.intersection(row), 'Invalid rejected capture receipt')
        require(image_info(raw), 'Rejected resume capture is not entirely RGB black')
        hashes.add(sha(raw));expected_captures.add('android/'+name)
        for suffix in ('','-after'):
            name='android/focus-'+stem+suffix+'.json';focus(obj(run,name),pid);expected_focus.add(name)
    names=set(run.namelist())
    require(expected_captures == {n for n in names if n.startswith('android/battle-resumed-attempt-') and n.endswith('.png')} and
            expected_focus == {n for n in names if n.startswith('android/focus-battle-resumed-attempt-') and n.endswith('.json')} and
            'android/focus-battle-resumed-accepted.json' not in names, 'Unexpected resume evidence inventory')
    log=string(run,'android/final-logcat.txt')
    warnings=[i for i,l in enumerate(log.splitlines(),1) if re.search(r'^W/GLThread\(\s*'+pid+r'\):.*EGL_BAD_SURFACE',l)]
    require(warnings, 'No same-process GLThread EGL warning')
    return dict(classification='SAME_PROCESS_BLACK_RESUME',apk_sha256=apk_sha,checkout=checkout,pid=pid,
                black_attempts=len(rows),unique_black_images=len(hashes),focus_samples=len(expected_focus),startup_samples=startup_count,
                initial_save_sha256=sha(auto),egl_warning_lines=warnings,
                limits='Initial saves only; no post-failure save read or causal root-cause proof')


def launcher_anr(matched, run):
    """Recognize an explicitly failed historical trial blocked before first frame."""
    no_success(run)
    require(string(run,'exit-code.txt') == '1', 'Expected failure exit')
    variant=string(run,'variant.txt');require(variant in ('control','patched'),'Unknown variant')
    for name in MATCHED + ('battle-reference.json','battle-reference.sha256'):
        require(read(matched,name) == read(run,name), 'Matched runtime receipt mismatch: '+name)
    reference(matched)
    actual={m:sha(read(matched,m+'.apk',1024**3)) for m in ('control','patched')}
    require(string(matched,'apks.sha256').split() == [actual['control'],'control.apk',actual['patched'],'patched.apk'], 'Variant APK digest mismatch')
    cmp=obj(matched,'variant-comparison.json');splice=obj(matched,'class-splice.json')
    require(cmp.get('status') == splice.get('status') == 'PASS' and all(cmp.get(m+'_sha256') == actual[m] for m in actual), 'Invalid matched receipts')
    require(not any(n.startswith('android/') and n.endswith(('.png','-trace.json','-tap.json')) for n in run.namelist()), 'Trial reached frame/input evidence')
    resumed(string(run,'final-activities.txt'),COMPONENT)
    expected=r'Window\{[^}]* Application Not Responding: '+re.escape(LAUNCHER)+r'\}'
    focus_rows=WINDOW.findall(string(run,'final-displays.txt'))
    require(len(focus_rows) == 1 and re.fullmatch(expected,focus_rows[0]), 'Launcher ANR not in current focus')
    events=string(run,'final-events.txt').splitlines()
    pattern=r'^I/am_anr\s*\(\s*\d+\): \[\d+,([1-9][0-9]*),'+re.escape(LAUNCHER)+r','
    pids=sorted({m[1] for line in events if (m:=re.match(pattern,line))})
    require(len(pids) == 1, 'Missing or ambiguous launcher ANR event')
    require(not any(PACKAGE in line and re.search(r'am_crash|am_anr',line) for line in events), 'Game crash/ANR also present; not isolated launcher failure')
    return dict(classification='LAUNCHER_ANR_BEFORE_FIRST_FRAME',variant=variant,apk_sha256=actual[variant],
                launcher_pid=pids[0],black_attempts=0,limits='Blocked before battle capture; not an EGL recovery outcome')


def audit(build_path,run_path,build_digest,run_digest,kind,checkout=None):
    with verified_zip(build_path,build_digest) as build, verified_zip(run_path,run_digest) as run:
        if kind == 'black-resume':
            result=black_resume(build,run,checkout)
        elif kind == 'launcher-anr':
            result=launcher_anr(build,run)
        else:
            raise ValueError('Unsupported failure signature')
        return dict(classification_verified=True,runtime_status='FAIL',**result,
                    build_archive_sha256=build_digest,runtime_archive_sha256=run_digest)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('build',type=Path);p.add_argument('runtime',type=Path)
    p.add_argument('--sha256',nargs=2,required=True);p.add_argument('--kind',choices=('black-resume','launcher-anr'),required=True)
    p.add_argument('--checkout')
    a=p.parse_args()
    try:
        print(json.dumps(audit(a.build,a.runtime,*a.sha256,a.kind,a.checkout),indent=2))
    except (ValueError,TypeError,KeyError,AttributeError,OSError,BadZipFile,RuntimeError) as exc:
        p.exit(1,'Failure classification refused: '+str(exc)+'\n')


if __name__=='__main__':
    main()
