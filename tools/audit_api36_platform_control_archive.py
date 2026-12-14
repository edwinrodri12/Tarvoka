"""Replay one exact invalid API36 native control; never certify game navigation."""
import hashlib
import json
import re
import struct
import sys
import zipfile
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


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('Usage: audit_api36_platform_control_archive.py CONTROL.zip')
    print(json.dumps(audit(sys.argv[1]), indent=2))
