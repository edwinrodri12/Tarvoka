"""Audit the exact first native bar matrix, preserving its failed positive control."""
import hashlib
import io
import json
import re
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

from PIL import Image, ImageChops

SHA = '36c4fd661c70486028ad1de21c9cbde6d6d0d8cd3c3c99a5c3440ae4fe6bab3a'
HEAD = 'c50627e6b5dcd0a8911b1cc790ff11d2ae691be8'
APK = '6619e99dc8c644ef63f7230c00618fa8812c548c61c150c36253b15ddf6c91c1'
PACKAGE = 'com.tarvoka.qa.edgecontrol'
MODES = {'normal': ('2190', True, True, 2, False),
         'status-hidden': ('2673', False, True, 1, True),
         'navigation-hidden': ('3319', True, False, 1, False),
         'immersive': ('3991', False, False, 1, False)}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def audit(path):
    require(sha(Path(path).read_bytes()) == SHA, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        require(len(z.namelist()) == len(set(z.namelist())) == 56 and z.testzip() is None, 'Archive inventory/CRC mismatch')
        def read(name):
            return z.read(name).decode('utf-8')
        require(read('harness_commit.txt').strip() == HEAD, 'Harness mismatch')
        require(read('device.txt').splitlines() == ['x86_64,arm64-v8a', '4096'], 'Device mismatch')
        sources = dict(reversed(line.split()) for line in read('source.sha256').splitlines())
        require(set(sources) == {'lab/control.apk','lab/AndroidManifest.xml','lab/ControlActivity.java'}, 'Source inventory mismatch')
        for file in ('control.apk','AndroidManifest.xml','ControlActivity.java'):
            require(sha(z.read(file)) == sources['lab/'+file], 'Source SHA mismatch')
        require(sources['lab/control.apk'] == APK, 'APK mismatch')
        with zipfile.ZipFile(io.BytesIO(z.read('control.apk'))) as apk:
            require(apk.testzip() is None and set(apk.namelist()) == {'AndroidManifest.xml','resources.arsc','classes.dex','META-INF/CONTROL.SF','META-INF/CONTROL.RSA','META-INF/MANIFEST.MF'}, 'APK inventory/CRC mismatch')
            require(apk.read('classes.dex').startswith(b'dex\n'), 'DEX missing')
        report = json.loads(read('result.json'))
        require(report['schema'] == 2 and report['matrix_valid'] is False and all(report[k] is False for k in ('game_installed','game_certified','hardware_certified')), 'Scope mismatch')
        require(set(report['trials']) == set(MODES), 'Mode mismatch')
        action = json.loads(read('navigation-hidden-education-action.json'))
        nodes = list(ET.fromstring(read('navigation-hidden-education-xml')).iter('node'))
        buttons = [n for n in nodes if n.get('resource-id') == 'com.android.systemui:id/ok' and n.get('text') == 'Got it' and n.get('package') == 'com.android.systemui' and n.get('clickable') == 'true' and n.get('enabled') == 'true']
        require(len(buttons) == 1 and buttons[0].get('bounds') == '[1566,455][1761,587]' and action == {'observed':True,'tap_count':1,'point':[1663,521]}, 'Education receipt mismatch')
        observations = {}
        for mode,(pid,status,nav,ready,delivered) in MODES.items():
            row = report['trials'][mode]
            events = ['started edge=1','progress','committed'] if delivered else []
            require(row['valid'] is True and row['pid'] == pid and row['ready_records'] == ready and row['events'] == events and row['exact_sequence'] is delivered and row['swipe'] == [2240,540,1940,540,450], 'Trial mismatch')
            require(report['delivery_by_mode'][mode] == ('DELIVERED' if delivered else 'NOT_DELIVERED'), 'Delivery mismatch')
            require(row['right_region'] == [2198,0,2280,1080], 'Inset mismatch')
            focus = []
            for phase in ('before','after'):
                dump = read(mode+'-'+phase+'-displays.txt')
                rows = re.findall(r'(?m)^\s*mCurrentFocus=(.*)$',dump)
                require(len(rows) == 1 and re.fullmatch(r'Window\{\w+ u0 '+re.escape(PACKAGE+'/'+PACKAGE+'.ControlActivity')+r'\}',rows[0]), 'Focus mismatch')
                focus.append(rows[0])
                require(re.findall(r'(?m)^\s*mSystemGestureExclusion=(.*)$',dump) == ['SkRegion()'], 'Exclusion mismatch')
                require(re.findall(r'(?m)^\s*mRotation=(.*)$',dump) == ['1 mDeferredRotationPauseCount=0'], 'Rotation mismatch')
                for bar,visible in [('statusBars',status),('navigationBars',nav)]:
                    require(set(re.findall(r'type='+bar+r'\b[^\n]*?visible=(true|false)\b',dump)) == {str(visible).lower()}, 'Bar visibility mismatch')
                log = read(mode+'-'+phase+'-log.txt')
                observed = re.findall(r'(?m)^I/TARVOKA_EDGE_CONTROL\(\s*'+pid+r'\): (.*)$',log)
                require(observed == ['ready mode='+mode]*ready + (events if phase == 'after' else []), 'App log mismatch')
            require(focus[0] == focus[1], 'Window changed')
            system = read(mode+'-system-log.txt').splitlines()
            registrations = sum(focus[0]+': Setting back callback ' in l and 'mPriority=0, mIsAnimationCallback=true' in l for l in system)
            dispatches = sum('startBackNavigation currentTask=' in l and 'currentFocus='+focus[0] in l for l in system)
            relaunches = sum('finishDrawing of relaunch: '+focus[0] in l for l in system)
            require(registrations == 1 and dispatches == int(delivered) and relaunches == int(mode=='normal'), 'System chronology mismatch')
            images = []
            for phase in ('before','after'):
                data = z.read(mode+'-'+phase+'.png')
                require(sha(data) == row['screenshot_sha256'][phase], 'Frame SHA mismatch')
                with Image.open(io.BytesIO(data)) as im:
                    require(im.format == 'PNG' and im.size == (2280,1080), 'Frame geometry mismatch')
                    images.append(im.convert('RGB'))
            box = ImageChops.difference(*images).getbbox()
            require(bool(box) == (mode in ('normal','status-hidden')), 'Frame change mismatch')
            observations[mode] = dict(pid=pid,ready_records=ready,registered=registrations,dispatches=dispatches,relaunches=relaunches,rgb_change_bbox=box,callback_delivered=delivered)
        return dict(schema=1,scope='historical_failed_native_matrix_only',source_commit=HEAD,archive_sha256=SHA,apk_sha256=APK,apk_crc_verified=True,observations=observations,matrix_valid=False,bar_causality_proven=False,game_certified=False,hardware_certified=False)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('Usage: audit_api36_bar_matrix_archive.py MATRIX.zip')
    print(json.dumps(audit(sys.argv[1]), indent=2))
