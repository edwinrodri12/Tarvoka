#!/usr/bin/env python3
"""Independently replay archived battle lifecycle evidence, without ADB.

Checks consistency of an isolated x86_64 emulator run, not physical hardware
or cryptographic authenticity of the runner. No production files are written.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image, ImageChops
from check_android_menu_identity import check as identity

APK = 'TARVOKA-playable-emulator-qa.apk'
PKG = 'com.edwinrodri12.tarvoka.playableqa'
VIEWPORT = (2280, 1080)
SAVES = {'first': ('first-auto', 'after_first'), 'manual': ('first-manual', 'after_first'),
         'second': ('second-auto', 'after_second'), 'third': ('third-auto', 'after_third')}
STAGES = {'launch': None, 'battle-initial': 'launch', 'battle-first': 'launch',
          'command': 'battle-first', 'battle-saved': 'launch', 'battle-resumed': 'battle-saved',
          'battle-second': 'launch', 'cold-home': 'launch', 'battle-cold': 'cold-home',
          'battle-third': 'cold-home'}
TAPS = {'home': 'home', 'end_initial': 'battle', 'menu_after_first': 'battle', 'save': 'command',
        'resume': 'command', 'end_after_first': 'battle', 'home_relaunch': 'home', 'end_relaunch': 'battle'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8'))


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def screenshot(path, target=None):
    with Image.open(path) as im:
        require(im.format == 'PNG' and im.size == VIEWPORT, f'Bad PNG viewport: {path}')
        rgb = im.convert('RGB')
    if target in ('home', 'command'):
        identity(path, target)
    elif target == 'battle':
        def fraction(rect, predicate):
            pixels = rgb.crop(rect).resize((160, 90), Image.Resampling.BOX)
            return sum(predicate(*p) for p in pixels.getdata()) / 14400
        green = fraction((350,100,1930,980), lambda r,g,b: g > r+8 and g > b+8 and g > 45)
        gold = fraction((850,12,1430,85), lambda r,g,b: r > 150 and g > 105 and r > g and g > b+30)
        require(green >= .25 and gold >= .005, f'Expected battle map and HUD: {path}')
    return rgb.resize((160, 90), Image.Resampling.BOX)


def difference(a, b):
    return sum(max(p) >= 24 for p in ImageChops.difference(a,b).getdata()) / 14400


def trace(root, stage, reference):
    rows = read_json(root/(stage+'-trace.json'))
    require(isinstance(rows,list) and 2 <= len(rows) <= 25, f'Bad trace length: {stage}')
    target = 'home' if stage in ('launch','cold-home') else 'command' if stage == 'command' else 'battle'
    for i,row in enumerate(rows,1):
        require(row['file'] == f'{stage}-attempt-{i:02d}.png', f'Bad trace filename: {stage}')
    accepted = []
    for row in rows[-2:]:
        path = root/row['file']
        sha = digest(path)
        require(row['status'] == 'READY' and row['evidence']['sha256'] == sha, f'Bad accepted SHA/status: {path}')
        require((row['evidence']['width'],row['evidence']['height']) == VIEWPORT, f'Bad trace viewport: {path}')
        frame = screenshot(path,target)
        if reference is None:
            require(row['delta'] is None, f'Unexpected initial delta: {path}')
        else:
            d = difference(reference,frame)
            require(abs(d-row['delta']) <= .000001, f'Bad trace delta: {path}')
            require(d <= .15 if stage in ('battle-resumed','cold-home') else d >= .15, f'Bad transition: {path}')
        accepted.append(sha)
    final = root/(stage+'.png')
    require(digest(final) == accepted[-1], f'Final frame differs from trace: {stage}')
    return {'accepted_sha256':accepted,'final_sha256':accepted[-1]}, screenshot(final,target)


def audit(checkout, apk_dir, archive, require_reference=False):
    apk_dir, archive = Path(apk_dir), Path(archive)
    root = archive/'android'
    require(re.fullmatch(r'[0-9a-f]{40}',checkout), 'Invalid expected checkout')
    sha = digest(apk_dir/APK)
    for folder in (apk_dir,archive):
        require((folder/'source_commit.txt').read_text().strip() == checkout, 'Checkout mismatch')
        require((folder/'apk.sha256').read_text().split() == [sha,APK], 'APK SHA mismatch')
    ref = read_json(archive/'battle-reference.json')
    receipt = read_json(root/'active-battle-receipt.json')
    require(receipt['status'] == 'PASS' and receipt['apk_sha256'] == sha and receipt['physical_phone'] is False, 'Invalid battle receipt')
    original,cold = receipt['original_pid'],receipt['cold_pid']
    require(all(isinstance(x,str) and re.fullmatch(r'[1-9][0-9]*',x) for x in (original,cold)) and original != cold, 'Invalid process identities')
    require(ref['schema'] == 1 and ref['physical'] == list(VIEWPORT) and ref['canvas'] == [1520,720], 'Invalid reference geometry')
    require(set(ref['points']) == set(TAPS) and set(receipt['saves']) == set(SAVES), 'Missing tap or save keys')
    states = [ref[k] for k in ('initial','after_first','after_second','after_third')]
    require(all(s['version'] == 1 and s['faction'] == 0 and s['winner'] == -1 and s['units'] for s in states)
            and all(a != b for a,b in zip(states,states[1:])), 'Invalid distinct reference states')
    for key,(filename,expected) in SAVES.items():
        path = root/(filename+'.json')
        require(read_json(path) == ref[expected] and digest(path) == receipt['saves'][key], f'Save mismatch: {key}')
    require(receipt['saves']['first'] == receipt['saves']['manual'], 'Manual slot differs from first turn')
    # The permanent workflow also archives the reference and its hash with the APK.
    # Historical trial predates that receipt, so only compare when present.
    if require_reference or (apk_dir/'battle-reference.sha256').exists() or (archive/'battle-reference.sha256').exists():
        expected = [digest(archive/'battle-reference.json'),'battle-reference.json']
        for folder in (apk_dir,archive):
            require((folder/'battle-reference.sha256').read_text().split() == expected
                    and digest(folder/'battle-reference.json') == expected[0], 'Reference SHA mismatch')
    frames,report = {},{}
    for stage,reference in STAGES.items():
        report[stage],frames[stage] = trace(root,stage,frames.get(reference))
    for name,target in TAPS.items():
        point = ref['points'][name]
        require(isinstance(point,list) and len(point) == 2 and all(type(x) in (int,float) and 0 < x < 1 for x in point), f'Bad reference point: {name}')
        tap = read_json(root/(name+'-tap.json'))
        physical = [2216,60] if name == 'menu_after_first' else [round(VIEWPORT[i]*x) for i,x in enumerate(point)]
        require(tap == {'control':name,'desktop_normalized':point,'physical':physical,
                        'pid':cold if name in ('home_relaunch','end_relaunch') else original}, f'Bad tap receipt: {name}')
        screenshot(root/(name+'-before-tap.png'),target)
        screenshot(root/(name+'-after-tap.png'))
    bg = (root/'background-activities.txt').read_text()
    resumed = [l for l in bg.splitlines() if re.search(r'mResumedActivity|topResumedActivity|ResumedActivity:',l)]
    require(resumed and not any(PKG+'/' in l for l in resumed), 'Background not established')
    events = (root/'events.txt').read_text()
    require(not any(PKG in l and re.search(r'am_crash|am_anr',l) for l in events.splitlines()), 'Crash or ANR')
    require(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION',(root/'final-logcat.txt').read_text()), 'Runtime error')
    return {'status':'PASS','checkout':checkout,'apk_sha256':sha,'original_pid':original,'cold_pid':cold,
            'saves':receipt['saves'],'taps':len(TAPS),'frames':report,'physical_phone':False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('checkout')
    p.add_argument('apk_directory',type=Path)
    p.add_argument('battle_archive',type=Path)
    p.add_argument('--require-reference',action='store_true')
    args = p.parse_args()
    try:
        print(json.dumps(audit(args.checkout,args.apk_directory,args.battle_archive,args.require_reference),indent=2))
    except (OSError,ValueError,KeyError,TypeError) as exc:
        p.exit(1,f'Battle archive audit failed: {exc}\n')


if __name__ == '__main__':
    main()
