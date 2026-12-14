"""Replay two immutable negative gesture archives; never certify navigation."""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

SOURCE = 'de497a6266027be60e29aaee766c40cb16189fda'
APK = 'd8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de'
COMPONENT = 'com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'
CASES = {
    'left': ('3f27757a8d855548d7f7f42616bf0cd3b468c881ea60c6d79314b47f4d94c2a9',
             '652fb71e91a094fd927e0299d0a7fe0a7023a7b4', [1, 540, 340, 540, 450], 127, True),
    'right': ('15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42',
              'c0c55b0e0e64b8c6830d268a2b2ce6d34d1895da', [2240, 540, 1940, 540, 450], 111, False),
}


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def audit(path, side):
    expected, harness, swipe, count, restaged = CASES[side]
    require(sha(Path(path).read_bytes()) == expected, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) == count and z.testzip() is None, 'Archive inventory/CRC mismatch')
        def read(name):
            return z.read('pending_orders/' + name)
        def text(name):
            return read(name).decode('utf-8')
        def obj(name):
            return json.loads(text('android/' + name))
        require(text('source_commit.txt').strip() == SOURCE, 'Source mismatch')
        require(text('harness_commit.txt').strip() == harness, 'Harness mismatch')
        require(text('apk.sha256').split() == [APK, 'TARVOKA-playable-emulator-qa.apk'], 'APK identity mismatch')
        device = obj('device.json')
        require(device['sdk'] == '36' and device['navigation_mode'] == '2' and device['qemu'] == ['1','1'], 'Wrong device profile')
        pid = text('android/initial-pid.txt').strip()
        require(re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid PID')
        act = obj('cancel_a-tap.json')
        captures = {p: sha(read('android/cancel_a-' + p + '.png')) for p in ('before','after')}
        require(act == dict(name='cancel_a', physical=None, pid=pid, method='SYSTEM_EDGE_SWIPE', swipe=swipe, captures=captures), 'Action or screenshot receipt mismatch')
        for phase in ('before','dispatch','after'):
            f = obj('focus-tap-cancel_a-' + phase + '.json')
            require(f['pid'] == pid, 'PID changed')
            w = f['windows']
            rows = re.findall(r'(?m)^\s*mCurrentFocus=([^\n]+)$', w)
            require(len(rows) == 1 and re.fullmatch(r'Window\{\w+ u0 ' + re.escape(COMPONENT) + r'\}', rows[0]), 'Focus mismatch')
            require(re.findall(r'(?m)^\s*mSystemGestureExclusion=(.*)$', w) == ['SkRegion()'], 'Gesture exclusion changed')
            for bar in ('statusBars','navigationBars'):
                require(set(re.findall(r'type=' + bar + r' frame=[^\n]*?visible=(true|false)', w)) == {'false'}, 'Expected immersive bars')
        logs = ['final-logcat.txt'] if side == 'left' else ['edge-before-log.txt','edge-after-log.txt','final-logcat.txt']
        require(all('TARVOKA_BACK_BRIDGE' not in text('android/' + n) for n in logs), 'Unexpected callback record')
        require(('pending_orders/android/restage_a-tap.json' in names) == restaged, 'Restaging chronology mismatch')
        if restaged:
            require(read('android/baseline.json') == read('android/cancel-a.json'), 'Unexpected left cancel checkpoint delta')
        return dict(side=side, artifact_sha256=expected, harness_commit=harness, source_commit=SOURCE, apk_sha256=APK, pid=pid, focus_retained=True, callback_records=0, screenshot_sha256=captures, screenshot_bytes_changed=captures['before'] != captures['after'], restage_observed=restaged, gesture_certified=False, physical_certified=False)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('Usage: audit_api36_failed_edge_archive.py LEFT.zip RIGHT.zip')
    print(json.dumps(dict(schema=1, scope='negative_archive_replay_only', navigation_certified=False, trials=[audit(sys.argv[1], 'left'),audit(sys.argv[2], 'right')]), indent=2))
