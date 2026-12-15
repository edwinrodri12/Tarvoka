#!/usr/bin/env python3
"""Drive actual four-field Android audio drafts and explicit apply; run-as is read-only.

The disposable x86_64 emulator has no physical audio device in this test.
"""
import argparse
import configparser
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import time
from PIL import Image, ImageChops
import android_nav_visible_guard as nav
from android_api36_audio_safety import validate_reference, verify_window, verify_action

CANVAS = (1520, 720)
PHYSICAL = (2280, 1080)
AUDIO = 'tarvoka_audio_v2.cfg'
FIELDS = ('master','music','effects','ambience')
DEFAULTS = (75,45,80,65)
PROTECTED = tuple(base + suffix for base in (
    'tarvoka_display_preferences_v1.cfg', 'tarvoka_autosave_v1.json',
    'tarvoka_battle_v1.json','tarvoka_audio_v1.cfg','tarvoka_sfx_v1.cfg') for suffix in ('', '.bak', '.tmp'))
RECTS = {'settings','sound','back','apply'} | {key+suffix for key in FIELDS for suffix in ('_slider','_label')}
STEPS = (('master_low',(0,45,80,65)),('music_high',(0,100,80,65)),
         ('effects_low',(0,100,0,65)),('ambience_high',(0,100,0,100)),
         ('master_high',(100,100,0,100)),('music_low',(100,0,0,100)),
         ('effects_high',(100,0,100,100)),('ambience_low',(100,0,100,0)))


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_reference(path):
    ref = json.loads(path.read_text())
    rects = validate_reference(ref)
    require(type(rects) is dict and set(rects) == RECTS, 'Missing native control rectangles')
    for name, box in rects.items():
        require(type(box) is list and len(box) == 4 and all(type(n) in (int, float) and math.isfinite(n) for n in box), 'Invalid rectangle: '+name)
        x0, y0, x1, y1 = box
        require(0 <= x0 < x1 <= 1 and 0 <= y0 < y1 <= 1, 'Offscreen control: '+name)
        # Godot serializes normalized float coordinates; reconstruct dimensions
        # with a bounded subpixel allowance for serialization, not layout.
        width, height = (x1-x0)*CANVAS[0], (y1-y0)*CANVAS[1]
        min_width = 100 if name.endswith('_slider') else 20
        min_height = 44 if name.endswith('_slider') or name in ('settings','sound','back','apply') else 12
        epsilon = 0.001
        require(width + epsilon >= min_width and height + epsilon >= min_height,
                f'Control too small: {name} ({width:.9f} x {height:.9f}; minimum {min_width} x {min_height})')
    for name, xy in {'settings':(456,750), 'sound':(2043,140), 'back':(2160,60)}.items():
        box = rects[name]
        center = ((box[0]+box[2])*PHYSICAL[0]/2, (box[1]+box[3])*PHYSICAL[1]/2)
        require(math.dist(center, xy) < 90, 'Native control differs from certified Android anchor: '+name)
    for a,b in zip(FIELDS,FIELDS[1:]):
        require(rects[a+'_slider'][3] <= rects[b+'_slider'][1], 'Sliders overlap or are reversed')
    require(rects['ambience_slider'][3] <= rects['apply'][1], 'Apply overlaps sliders')
    for key in FIELDS:
        require(rects[key+'_slider'][2] <= rects[key+'_label'][0], 'Value label overlaps slider')
        require(max(rects[key+'_slider'][1],rects[key+'_label'][1]) < min(rects[key+'_slider'][3],rects[key+'_label'][3]), 'Value label not in same row')
    return rects


def point(rects, name):
    if name.endswith(('_low','_high')):
        key, end = name.rsplit('_', 1)
        x0,y0,x1,y1 = rects[key+'_slider']
        x = x0*PHYSICAL[0]+3 if end == 'low' else x1*PHYSICAL[0]-3
    else:
        x0,y0,x1,y1 = rects[name]
        x = (x0+x1)*PHYSICAL[0]/2
    return round(x), round((y0+y1)*PHYSICAL[1]/2)


def parse_config(raw):
    require(0 < len(raw) <= 4096, 'Invalid audio preference file size')
    cfg = configparser.ConfigParser(interpolation=None, strict=True)
    cfg.optionxform = str
    try:
        cfg.read_string(raw.decode('utf-8'))
    except (UnicodeError, configparser.Error) as error:
        raise ValueError('Invalid audio preference syntax') from error
    require(cfg.sections() == ['audio'] and not cfg.defaults() and set(cfg['audio']) == {'version',*FIELDS}, 'Invalid audio preference schema')
    row = cfg['audio']
    require(row['version'] == '2' and all(re.fullmatch(r'0|[1-9][0-9]?|100', row[key]) for key in FIELDS), 'Invalid audio preference values')
    return tuple(int(row[key]) for key in FIELDS)


def crop_delta(first, second, box):
    pixels = tuple(round(n*PHYSICAL[i%2]) for i,n in enumerate(box))
    with Image.open(first) as a, Image.open(second) as b:
        require(a.size == b.size == PHYSICAL, 'Unexpected screenshot dimensions')
        delta = ImageChops.difference(a.convert('RGB').crop(pixels), b.convert('RGB').crop(pixels))
        return sum(max(p) >= 24 for p in delta.getdata()) / (delta.width*delta.height)


def settle_sound_install(out, package, adb, string, sleep, settle):
    """Allow a longer read-only broadcast wait; never skip the startup gate."""
    waits = []
    evidence_path = out / 'sound-startup-wait.json'

    def observed_adb(*args, **kwargs):
        if args != ('shell', 'am', 'wait-for-broadcast-idle'):
            return adb(*args, **kwargs)
        require(not waits, 'Repeated broadcast wait is not permitted')
        requested = kwargs.get('timeout')
        require(requested == 60, 'Unexpected shared startup timeout contract')
        kwargs['timeout'] = 120
        row = {'requested_seconds': requested, 'actual_seconds': 120, 'status': 'pending'}
        waits.append(row)
        evidence_path.write_text(json.dumps(waits, indent=2))
        try:
            result = adb(*args, **kwargs)
        except subprocess.TimeoutExpired:
            row['status'] = 'timeout'
            raise
        except Exception:
            row['status'] = 'error'
            raise
        else:
            row['status'] = 'returned'
            row['stdout'] = result.decode('utf-8', errors='replace').strip()
            return result
        finally:
            evidence_path.write_text(json.dumps(waits, indent=2))

    digest = settle(out, package, observed_adb, string, sleep)
    require(len(waits) == 1 and waits[0]['status'] == 'returned', 'Missing startup wait receipt')
    require(digest == sha((out / 'startup-preflight.json').read_bytes()), 'Startup receipt digest mismatch')
    return digest


def trial(apk, reference, out):
    import android_active_battle_lifecycle as qa
    import android_battle_startup as startup
    from check_android_menu_identity import check, scores, MIN_DICE
    rects = load_reference(reference)
    out.mkdir(parents=True, exist_ok=False)
    qemu = [qa.string('shell','getprop',p) for p in ('ro.kernel.qemu','ro.boot.qemu')]
    abis = qa.string('shell','getprop','ro.product.cpu.abilist')
    sdk = qa.string('shell','getprop','ro.build.version.sdk')
    navigation_mode = qa.string('shell','settings','get','secure','navigation_mode')
    page_size = qa.string('shell','getconf','PAGE_SIZE')
    require('1' in qemu and 'x86_64' in abis.split(',') and sdk == '36' and navigation_mode == '2' and page_size == '4096', 'Refusing non-QA API36 emulator')
    packages = qa.string('shell','pm','list','packages',qa.PKG)
    require('package:'+qa.PKG not in packages.splitlines(), 'Refusing existing game installation')
    (out/'device.json').write_text(json.dumps(dict(qemu=qemu,abis=abis,sdk=sdk,navigation_mode=navigation_mode,page_size=page_size,initial_packages=packages)))
    installed = qa.string('install','--no-incremental','--no-streaming',str(apk))
    require('Success' in installed.splitlines(), 'APK install failed')
    (out/'install.txt').write_text(installed)
    component = qa.string('shell','cmd','package','resolve-activity','--brief','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER',qa.PKG).splitlines()[-1]
    require(component.startswith(qa.PKG+'/'), 'Launcher mismatch')
    (out/'launcher.txt').write_text(component)
    qa.adb('logcat','-c')
    startup_sha = settle_sound_install(out,qa.PKG,qa.adb,qa.string,time.sleep,startup.settle_install)
    pids = []

    def launch(stage):
        raw = qa.string('shell','am','start','-W','-n',component)
        (out/(stage+'-launch.txt')).write_text(raw)
        require('Status: ok' in raw.splitlines(), 'Launch failed')
        time.sleep(3)
        pid = qa.pid()
        pids.append(pid)
        (out/(stage+'-pid.txt')).write_text(pid)
        home = qa.await_frame(out, 'launch' if stage == 'initial' else 'cold-home', pid)
        check(home,'home')
        return pid

    def capture(stage, pid):
        verify_window(qa.focus(pid,out/f'focus-{stage}-before.json'),nav.bars)
        path = out/(stage+'.png')
        path.write_bytes(qa.adb('exec-out','screencap','-p'))
        with Image.open(path) as image:
            require(image.format == 'PNG' and image.size == PHYSICAL, 'Unexpected physical viewport')
        verify_window(qa.focus(pid,out/f'focus-{stage}-after.json'),nav.bars)
        return path

    def tap(name, stage, pid):
        capture(stage+'-pre',pid)
        xy = point(rects,name)
        action=dict(control=name,physical=list(xy),pid=pid)
        (out/(stage+'-tap.json')).write_text(json.dumps(action))
        verify_action(qa.focus(pid,out/f'focus-{stage}-dispatch.json'),action,rects,nav.check)
        qa.adb('shell','input','tap',*map(str,xy))
        time.sleep(1.2)
        return capture(stage+'-post',pid)

    def panel(stage, pid, sound_from=None):
        consecutive = 0
        for i in range(10):
            frame = capture(f'{stage}-{i+1:02d}',pid)
            marks = scores(frame,'settings')
            ready = marks['title'] >= MIN_DICE if sound_from else min(marks.values()) >= MIN_DICE
            if sound_from:
                ready = ready and all(crop_delta(sound_from,frame,rects[key+'_label']) > .003 for key in FIELDS)
            consecutive = consecutive + 1 if ready else 0
            if consecutive >= 2:
                return frame
            time.sleep(1)
        raise ValueError('Expected Settings header not rendered: '+stage)

    def open_sound(stage,pid):
        tap('settings',stage+'-settings',pid)
        screen = panel(stage+'-screen',pid)
        tap('sound',stage+'-sound',pid)
        return panel(stage+'-sound-panel',pid,screen)

    def listing():
        return set(qa.string('shell','run-as',qa.PKG,'ls','-1','files').splitlines())

    def read_file(name):
        raw = qa.adb('exec-out','run-as',qa.PKG,'cat','files/'+name)
        require(0 < len(raw) <= 262144, 'Unexpected protected file size: '+name)
        return raw

    def protected(stage):
        files = listing()
        result = {name: sha(read_file(name)) if name in files else None for name in PROTECTED}
        (out/(stage+'-protected.json')).write_text(json.dumps(result,sort_keys=True))
        require(AUDIO+'.tmp' not in files, 'Stale temporary audio preferences')
        return result

    def expect_config(stage, expected, pid):
        for _ in range(12):
            if AUDIO in listing():
                raw = read_file(AUDIO)
                if parse_config(raw) == expected:
                    qa.focus(pid,out/f'focus-{stage}-config.json')
                    (out/(stage+'.cfg')).write_bytes(raw)
                    return raw
            time.sleep(.5)
        raise ValueError('Actual touch did not persist expected audio levels: '+stage)

    try:
        original = launch('initial')
        baseline = protected('baseline')
        require(AUDIO not in listing(), 'Fresh QA profile unexpectedly has audio config')
        initial_panel = open_sound('initial',original)
        require(AUDIO not in listing() and protected('open') == baseline, 'Read-only sound navigation wrote preferences')
        config_hashes = {}
        draft_hashes = {}
        previous = None
        for control, values in STEPS:
            frame = tap(control,control+'-draft',original)
            key = control.rsplit('_',1)[0]
            require(crop_delta(out/(control+'-draft-pre.png'),frame,rects[key+'_label']) > .003, 'Draft did not visibly change label: '+control)
            for other in FIELDS:
                if other!=key:
                    require(crop_delta(out/(control+'-draft-pre.png'),frame,rects[other+'_label']) <= .04, 'Draft altered unrelated visible label: '+other)
            current = read_file(AUDIO) if AUDIO in listing() else None
            require(current == previous, 'Draft changed persisted profile before Apply')
            draft_hashes[control] = None if current is None else sha(current)
            # Persist independently replayable read-only evidence before Apply.
            (out/(control+'-draft-profile.json')).write_text(json.dumps({'present':current is not None,'sha256':draft_hashes[control]}))
            if current is not None:
                (out/(control+'-draft.cfg')).write_bytes(current)
            qa.focus(original,out/f'focus-{control}-draft-config.json')
            require(protected(control+'-draft') == baseline, 'Draft changed protected files')
            tap('apply',control+'-apply',original)
            raw = expect_config(control,values,original)
            config_hashes[control] = sha(raw)
            previous = raw
            require(protected(control) == baseline, 'Apply modified protected state')
        tap('back','back-before-cold',original)
        reopen = out/'reopen-home'
        reopen.mkdir()
        check(qa.await_frame(reopen,'launch',original),'home')
        before = open_sound('persisted-before-cold',original)
        raw_before = expect_config('persisted-before-cold',STEPS[-1][1],original)
        # All four labels actually changed, not just an unrendered backing file.
        require(all(crop_delta(initial_panel,before,rects[key+'_label']) > .003 for key in FIELDS), 'Visible audio labels did not change')
        qa.adb('shell','am','force-stop',qa.PKG)
        try:
            old = qa.string('shell','pidof',qa.PKG)
        except subprocess.CalledProcessError as error:
            if error.returncode != 1:
                raise
            old = ''
        require(not old, 'Force-stop did not retire original process')
        cold = launch('cold')
        require(cold != original, 'Expected a new Android PID')
        after = open_sound('persisted-after-cold',cold)
        raw_after = expect_config('persisted-after-cold',STEPS[-1][1],cold)
        require(raw_before == raw_after and protected('cold') == baseline, 'Cold start altered saved settings or non-audio state')
        deltas = {key: crop_delta(before,after,rects[key]) for key in RECTS if key.endswith(('_slider','_label'))}
        require(max(deltas.values()) <= .04, 'Cold-start visible controls differ from committed sound settings')
        events = qa.string('logcat','-d','-b','events','-v','brief')
        (out/'events.txt').write_text(events)
        require(not any(qa.PKG in row and re.search(r'am_crash|am_anr',row) for row in events.splitlines()), 'Game crash or ANR')
        for pid in pids:
            log = qa.string('logcat','-d','--pid='+pid,'-v','brief')
            (out/f'logcat-{pid}.txt').write_text(log)
            require(not re.search(r'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script',log,re.I), 'Game runtime error in sound settings trial')
        report = dict(status='PASS',apk_sha256=sha(apk.read_bytes()),reference_sha256=sha(reference.read_bytes()),
                      original_pid=original,cold_pid=cold,config_sha256=config_hashes,draft_previous_sha256=draft_hashes,
                      persisted_levels=list(STEPS[-1][1]),cold_visual_delta=deltas,
                      protected=baseline,startup_sha256=startup_sha,physical_device=False,audio_output_tested=False,
                      safe_navigation=True,scroll_certified=False)
        (out/'receipt.json').write_text(json.dumps(report,indent=2))
        print('PASS Android API36 safe audio: eight draft/apply pairs, visible system navigation, cold relaunch, protected state')
    finally:
        for pid in pids:
            try:
                (out/f'logcat-{pid}.txt').write_bytes(qa.adb('logcat','-d','--pid='+pid,'-v','brief'))
            except subprocess.SubprocessError:
                pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('reference',type=Path)
    p.add_argument('--apk',type=Path)
    p.add_argument('--out',type=Path)
    p.add_argument('--validate-reference',action='store_true')
    a = p.parse_args()
    if a.validate_reference:
        load_reference(a.reference)
        print('PASS native sound control reference geometry')
    else:
        require(a.apk is not None and a.out is not None, 'APK and output required')
        trial(a.apk,a.reference,a.out)


if __name__ == '__main__':
    main()
