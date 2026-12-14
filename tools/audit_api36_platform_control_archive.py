"""Replay one exact invalid API36 native control; never certify game navigation."""
import hashlib
import json
import re
import struct
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

SHA = '6062b0c895d82ce2cf74ece9ac653bdc533f43035bb14f410c1e8aa68152611b'
COMPONENT = 'com.tarvoka.qa.edgecontrol/com.tarvoka.qa.edgecontrol.ControlActivity'
FILES = {'AndroidManifest.xml', 'ControlActivity.java', 'device.txt',
         'immersive-after-activities.txt', 'immersive-after-displays.txt',
         'immersive-after-log.txt', 'immersive-after.png',
         'immersive-before-activities.txt', 'immersive-before-displays.txt',
         'immersive-before-log.txt', 'immersive-before.png', 'immersive-launch.txt',
         'immersive-system-log.txt', 'install.txt', 'normal-before-log.txt',
         'normal-launch.txt', 'normal-system-log.txt', 'source.sha256', 'result.json'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def messages(log, pid):
    pattern = re.compile(r'^I/TARVOKA_EDGE_CONTROL\s*\(\s*' + pid + r'\):\s*(.*)$')
    return [m.group(1) for line in log.splitlines() if (m := pattern.fullmatch(line))]


def focus(dump):
    rows = re.findall(r'^\s*mCurrentFocus=(.*)$', dump, re.M)
    require(len(rows) == 1, 'Missing or ambiguous focus')
    return rows[0]


def audit(path):
    require(sha(Path(path).read_bytes()) == SHA, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(FILES) and set(names) == FILES and z.testzip() is None,
                'Archive inventory or CRC mismatch')
        def read(name):
            return z.read(name).decode('utf-8')
        report = json.loads(read('result.json'))
        require(report['verdict'] == 'INVALID_CONTROL' and
                all(report[k] is False for k in ('game_installed', 'game_certified', 'hardware_certified')),
                'Unexpected verdict or certification claim')
        require(read('device.txt').splitlines() == ['x86_64,arm64-v8a', '4096'], 'Device mismatch')
        source = dict(reversed(line.split()) for line in read('source.sha256').splitlines())
        require(set(source) == {'lab/control.apk', 'lab/AndroidManifest.xml', 'lab/ControlActivity.java'},
                'Source receipt inventory mismatch')
        for name in ('AndroidManifest.xml', 'ControlActivity.java'):
            require(source['lab/' + name] == sha(z.read(name)), 'Source hash mismatch')
        normal, immersive = report['normal'], report['immersive']
        for mode, record in [('normal', normal), ('immersive', immersive)]:
            require(record['mode'] == mode and record['valid'] is False and
                    record['swipe'] == [2240, 540, 1940, 540, 450], 'Trial mismatch')
            require(re.fullmatch(r'[1-9][0-9]*', record['pid']), 'Invalid PID')
        require(normal['error'] == 'Unexpected control baseline' and
                immersive['error'] == 'Control not focused', 'Unexpected failure mode')
        n = messages(read('normal-before-log.txt'), normal['pid'])
        require(n == ['ready immersive=false'] * 3, 'Normal baseline changed')
        require('is relaunching' in read('normal-system-log.txt'), 'Relaunch evidence absent')
        i = messages(read('immersive-before-log.txt'), immersive['pid'])
        a = messages(read('immersive-after-log.txt'), immersive['pid'])
        require(i == a == ['ready immersive=true'], 'Unexpected immersive callback log')
        before = read('immersive-before-displays.txt')
        after = read('immersive-after-displays.txt')
        require(re.fullmatch(r'Window\{\w+ u0 ' + re.escape(COMPONENT) + r'\}', focus(before)),
                'Wrong pre-swipe focus')
        require(re.fullmatch(r'Window\{\w+ u0 ImmersiveModeConfirmation\}', focus(after)),
                'System overlay evidence absent')
        require(immersive['right_region'] == [2198, 0, 2280, 1080] and
                immersive['bars'] == {'statusBars': 'false', 'navigationBars': 'false'},
                'Pre-swipe inset receipt changed')
        require(re.findall(r'^\s*mSystemGestureExclusion=(.*)$', before, re.M) == ['SkRegion()'],
                'Unexpected gesture exclusion')
        frames = {}
        for phase in ('before', 'after'):
            png = z.read('immersive-' + phase + '.png')
            require(png[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', png[16:24]) == (2280,1080),
                    'Screenshot dimensions mismatch')
            frames[phase] = sha(png)
        return dict(schema=1, artifact_sha256=SHA, run_id=49328539744, artifact_id=16776326405,
                    normal_ready_records=len(n), normal_swipe_observed=False,
                    immersive_before_focus=focus(before), immersive_after_focus=focus(after),
                    immersive_callback_records=len(a)-len(i), immersive_frames_sha256=frames,
                    source_hashes_verified=2, control_apk_bytes_present=False,
                    control_valid=False, game_certified=False, hardware_certified=False)


ACK_SHA = 'eeffa210a9bf549da3265575e5d199f04b209b3e4c240e9df624aa29b40fb64f'
ACK_FILES = (FILES - {'immersive-after-activities.txt', 'immersive-after-displays.txt',
                      'immersive-after-log.txt', 'immersive-after.png'}) | {
    'immersive-education-before.txt', 'immersive-education-controlled.txt',
    'immersive-education-restored.txt', 'normal-after-activities.txt',
    'normal-after-displays.txt', 'normal-after-log.txt', 'normal-after.png',
    'normal-before-activities.txt', 'normal-before-displays.txt', 'normal-before.png'}


def audit_acknowledged(path):
    require(sha(Path(path).read_bytes()) == ACK_SHA, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(ACK_FILES) and set(names) == ACK_FILES and z.testzip() is None,
                'Archive inventory or CRC mismatch')
        def read(name):
            return z.read(name).decode('utf-8')
        report = json.loads(read('result.json'))
        require(report['verdict'] == 'INVALID_CONTROL' and report['immersive_education_preacknowledged'] is True and
                all(report[k] is False for k in ('game_installed', 'game_certified', 'hardware_certified')),
                'Unexpected verdict or certification claim')
        require(read('device.txt').splitlines() == ['x86_64,arm64-v8a', '4096'], 'Device mismatch')
        source = dict(reversed(line.split()) for line in read('source.sha256').splitlines())
        require(set(source) == {'lab/control.apk', 'lab/AndroidManifest.xml', 'lab/ControlActivity.java'},
                'Source receipt inventory mismatch')
        for name in ('AndroidManifest.xml', 'ControlActivity.java'):
            require(source['lab/' + name] == sha(z.read(name)), 'Source hash mismatch')
        setting = [read('immersive-education-' + phase + '.txt').strip()
                   for phase in ('before', 'controlled', 'restored')]
        require(setting == ['', 'confirmed', 'null'], 'Education setting receipt changed')
        n, i = report['normal'], report['immersive']
        require(n['mode'] == 'normal' and i['mode'] == 'immersive' and
                n['swipe'] == i['swipe'] == [2240, 540, 1940, 540, 450], 'Trial mismatch')
        require(n['valid'] is True and i['valid'] is False and i['error'] == 'Control not focused',
                'Trial validity mismatch')
        for record in (n, i):
            require(re.fullmatch(r'[1-9][0-9]*', record['pid']) and record['ready_records'] == 1,
                    'PID or baseline mismatch')
        events = ['started edge=1', 'progress', 'committed']
        require(n['events'] == events and [n[k] for k in ('started', 'progress', 'committed', 'cancelled')] == [1,1,1,0],
                'Unexpected normal callbacks')
        require(messages(read('normal-before-log.txt'), n['pid']) == ['ready immersive=false'] and
                messages(read('normal-after-log.txt'), n['pid']) == ['ready immersive=false'] + events,
                'Normal log evidence mismatch')
        require(messages(read('immersive-before-log.txt'), i['pid']) == ['ready immersive=true'],
                'Immersive baseline mismatch')
        normal_focus = [focus(read('normal-' + phase + '-displays.txt')) for phase in ('before','after')]
        require(normal_focus[0] == normal_focus[1] and
                re.fullmatch(r'Window\{\w+ u0 ' + re.escape(COMPONENT) + r'\}', normal_focus[0]),
                'Normal focus lost')
        immersive_focus = focus(read('immersive-before-displays.txt'))
        require(re.fullmatch(r'Window\{\w+ u0 ImmersiveModeConfirmation\}', immersive_focus),
                'Expected pre-gesture overlay missing')
        require(n['right_region'] == [2198,0,2280,1080] and
                n['bars'] == {'statusBars': 'true', 'navigationBars': 'true'}, 'Normal inset mismatch')
        frames = {name: sha(z.read(name)) for name in ('normal-before.png','normal-after.png','immersive-before.png')}
        require(frames['normal-before.png'] != frames['normal-after.png'], 'Normal screenshots identical')
        return dict(schema=1, artifact_sha256=ACK_SHA, run_id=49329357357, artifact_id=16776806688,
                    normal_platform_callbacks=events, normal_control_valid=True,
                    immersive_focus_before_swipe=immersive_focus, immersive_swipe_observed=False,
                    education_setting=setting, screenshot_sha256=frames,
                    control_valid=False, game_certified=False, hardware_certified=False)


PAIR_SHA = '689fa7f11d101139d774053cf2590698e5d34a7b245a132a73a5d3f5fdeea755'
PAIR_FILES = (ACK_FILES - {'immersive-education-before.txt', 'immersive-education-controlled.txt',
                           'immersive-education-restored.txt'}) | {
    'immersive-after-activities.txt', 'immersive-after-displays.txt',
    'immersive-after-log.txt', 'immersive-after.png',
    'education-action.json', 'education-after-activities.txt',
    'education-after-displays.txt', 'education-after.png',
    'education-before-displays.txt', 'education-before.png', 'education.xml'}


def audit_valid_pair(path):
    """A native callback is registered in both modes, but only one dispatches."""
    require(sha(Path(path).read_bytes()) == PAIR_SHA, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(PAIR_FILES) == 33 and set(names) == PAIR_FILES and z.testzip() is None,
                'Archive inventory/CRC mismatch')
        def read(name):
            return z.read(name).decode('utf-8')
        def png(name):
            data = z.read(name)
            require(data[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', data[16:24]) == (2280,1080),
                    'PNG geometry mismatch')
            return sha(data)
        report = json.loads(read('result.json'))
        require(report['schema'] == 1 and report['verdict'] == 'IMMERSIVE_CONTROL_NOT_DELIVERED' and
                report['immersive_education_method'] == 'visible_system_dialog_only' and
                all(report[k] is False for k in ('game_installed','game_certified','hardware_certified')),
                'Unexpected scope or verdict')
        require(read('device.txt').splitlines() == ['x86_64,arm64-v8a','4096'], 'Device mismatch')
        require('Success' in read('install.txt').splitlines(), 'Install receipt missing')
        source = dict(reversed(row.split()) for row in read('source.sha256').splitlines())
        require(set(source) == {'lab/control.apk','lab/AndroidManifest.xml','lab/ControlActivity.java'},
                'Source inventory mismatch')
        for name in ('AndroidManifest.xml','ControlActivity.java'):
            require(sha(z.read(name)) == source['lab/'+name], 'Source digest mismatch')
        action = json.loads(read('education-action.json'))
        require(action == report['immersive']['education'] == {'observed':True,'tap_count':1,'point':[1663,521]},
                'Education action mismatch')
        nodes = list(ET.fromstring(read('education.xml')).iter('node'))
        titles = [n for n in nodes if n.get('resource-id') == 'com.android.systemui:id/immersive_cling_title'
                  and n.get('text') == 'Viewing full screen' and n.get('package') == 'com.android.systemui']
        buttons = [n for n in nodes if n.get('resource-id') == 'com.android.systemui:id/ok'
                   and n.get('text') == 'Got it' and n.get('package') == 'com.android.systemui'
                   and n.get('enabled') == 'true' and n.get('clickable') == 'true'
                   and n.get('class') == 'android.widget.Button']
        require(len(titles) == len(buttons) == 1, 'Education XML mismatch')
        bounds = re.fullmatch(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', buttons[0].get('bounds',''))
        require(bounds is not None, 'Button bounds absent')
        l,t,r,b = map(int,bounds.groups())
        require(0 < l < r < 2280 and 0 < t < b < 1080 and action['point'] == [(l+r)//2,(t+b)//2],
                'Education tap not on verified button')
        require(re.fullmatch(r'Window\{\w+ u0 ImmersiveModeConfirmation\}', focus(read('education-before-displays.txt'))),
                'Education focus absent')
        require(png('education-before.png') != png('education-after.png'), 'Education visual state unchanged')
        observations = {}
        for mode, events, visible, pid in [
                ('normal',['started edge=1','progress','committed'],'true','2054'),
                ('immersive',[],'false','2674')]:
            row = report[mode]
            require(row['mode'] == mode and row['valid'] is True and row['pid'] == pid and row['ready_records'] == 1 and
                    row['swipe'] == [2240,540,1940,540,450] and row['right_region'] == [2198,0,2280,1080],
                    'Trial identity mismatch')
            require(row['events'] == events and row['exact_sequence'] is bool(events) and
                    [row[k] for k in ('started','progress','committed','cancelled')] == ([1,1,1,0] if events else [0,0,0,0]),
                    'Callback receipt mismatch')
            baseline = ['ready immersive='+str(mode == 'immersive').lower()]
            require(messages(read(mode+'-before-log.txt'),pid) == baseline and
                    messages(read(mode+'-after-log.txt'),pid) == baseline + events,
                    'Callback log mismatch')
            before = read(mode+'-before-displays.txt')
            after = read(mode+'-after-displays.txt')
            window = focus(before)
            require(window == focus(after) and re.fullmatch(r'Window\{\w+ u0 '+re.escape(COMPONENT)+r'\}',window),
                    'Focus not retained')
            for dump in (before, after):
                require(re.findall(r'(?m)^\s*mSystemGestureExclusion=(.*)
    if len(sys.argv) != 2:
        raise SystemExit('Usage: audit_api36_platform_control_archive.py CONTROL.zip')
    digest = sha(Path(sys.argv[1]).read_bytes())
    fn = {ACK_SHA:audit_acknowledged,PAIR_SHA:audit_valid_pair}.get(digest,audit)
    print(json.dumps(fn(sys.argv[1]), indent=2))
,dump) == ['SkRegion()'],
                        'Gesture exclusion mismatch')
                require(set(re.findall(r'type=systemGestures frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=true[^\n]*sideHint=RIGHT\b',dump))
                        == {('2198','0','2280','1080')}, 'Right inset mismatch')
                for bar in ('statusBars','navigationBars'):
                    require(set(re.findall(r'type='+bar+r'\b[^\n]*?visible=(true|false)\b',dump)) == {visible},
                            'Actual bar visibility mismatch')
            require(row['bars'] == {'statusBars':visible,'navigationBars':visible}, 'Bar receipt mismatch')
            frames = {phase:png(mode+'-'+phase+'.png') for phase in ('before','after')}
            require(frames == row['screenshot_sha256'] and (frames['before'] != frames['after']) == bool(events),
                    'Visual receipt mismatch')
            system = read(mode+'-system-log.txt').splitlines()
            registered = [line for line in system if window+': Setting back callback ' in line
                          and 'mPriority=0, mIsAnimationCallback=true' in line]
            starts = [line for line in system if 'startBackNavigation currentTask=' in line and 'currentFocus='+window in line]
            require(len(registered) == 1 and len(starts) == int(bool(events)), 'System callback registration/dispatch mismatch')
            if mode == 'immersive':
                require(focus(read('education-after-displays.txt')) == window, 'Education did not restore focus')
            observations[mode] = dict(pid=pid, callback_registered=True, system_dispatch_records=len(starts),
                                      callbacks=events, screenshots=frames, valid_control=True)
        return dict(schema=1, scope='native_negative_pair_only', artifact_sha256=PAIR_SHA,
                    run_id=49330765322, artifact_id=16781820726, education_action=action,
                    observations=observations, immersive_callback_delivered=False,
                    game_certified=False, hardware_certified=False, control_apk_bytes_present=False)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('Usage: audit_api36_platform_control_archive.py CONTROL.zip')
    fn = audit_acknowledged if sha(Path(sys.argv[1]).read_bytes()) == ACK_SHA else audit
    print(json.dumps(fn(sys.argv[1]), indent=2))
