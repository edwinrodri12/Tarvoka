"""Replay exact combined-candidate normal/offline Surface evidence, not a release gate."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image

SOURCE = '316bf5bba4decab83ae7ad96eca7dca09daade0e'
APK = '934cb1d239df2a6fa656419833c52bfe7cd1e589fec6ecadf3f3a47a44c1dccf'
SAVE = '1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471'
COMPONENT = 'com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'
CASES = {
    'normal': ('828cf978887b4822a3dde65fe0525067e087860346fc7d5af692a2e5289f3185', 138, 25, '5126'),
    'offline': ('c2f54229a61c11096df7b9b9d4f0d776570a87d724d2972fbfd80b59b828c689', 200, 2, '4808'),
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def check_focus(data, pid):
    require(data['pid'] == pid, 'PID changed')
    rows = re.findall(r'(?m)^\s*mCurrentFocus=(.*)$', data['windows'])
    require(len(rows) == 1 and re.fullmatch(r'Window\{\w+ u0 ' + re.escape(COMPONENT) + r'\}', rows[0]), 'Focus mismatch')
    resumed = re.findall(r'(?m)^\s*(?:topResumedActivity|ResumedActivity|mResumedActivity)\s*[:=]\s*(.*)$', data['activities'])
    require(resumed and all(re.search(r'\bu0 ' + re.escape(COMPONENT) + r'(?=[\s}])', x) for x in resumed), 'Resumed activity mismatch')


def frame(data):
    with Image.open(io.BytesIO(data)) as image:
        require(image.format == 'PNG' and image.size == (2280,1080), 'PNG geometry mismatch')
        rgb = image.convert('RGB')
        extrema = rgb.getextrema()
        return {'sha256': sha(data), 'all_black': all(pair == (0,0) for pair in extrema),
                'rgb_extrema': extrema}


def audit(path, mode):
    digest, count, attempts, pid = CASES[mode]
    require(sha(Path(path).read_bytes()) == digest, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) == count and z.testzip() is None, 'Archive inventory/CRC mismatch')
        def read(name):
            return z.read('android/' + name)
        def obj(name):
            return json.loads(read(name))
        require(z.read('source_commit.txt').decode().strip() == SOURCE, 'Source mismatch')
        require(z.read('apk.sha256').decode().split() == [APK, 'TARVOKA-playable-emulator-qa.apk'], 'APK mismatch')
        require(read('initial-pid.txt').decode().strip() == read('resume-pid.txt').decode().strip() == pid, 'Original PID not retained')
        require(all(sha(read(n)) == SAVE for n in ('first-auto.json','first-manual.json')), 'First checkpoint mismatch')
        trace = obj('battle-resumed-trace.json')
        require(len(trace) == attempts, 'Attempt count mismatch')
        frames = []
        for index, row in enumerate(trace, 1):
            name = f'battle-resumed-attempt-{index:02d}.png'
            require(row['file'] == name and row['pid'] == pid, 'Trace identity mismatch')
            check_focus(obj(f'focus-battle-resumed-attempt-{index:02d}.json'), pid)
            data = frame(read(name))
            if mode == 'normal':
                require(row['status'] == 'REJECT' and data['all_black'], 'Normal failure evidence changed')
            else:
                require(row['status'] == 'READY' and not data['all_black'] and row['evidence']['sha256'] == data['sha256'], 'Offline frame evidence mismatch')
            frames.append(data)
        log = read('final-logcat.txt').decode()
        egl = [line for line in log.splitlines() if 'EGL_BAD_SURFACE' in line]
        queue = [line for line in log.splitlines() if 'BufferQueue has been abandoned' in line]
        require(len(egl) == 2 and len(queue) == 1 and all(re.search(r'\(\s*' + pid + r'\)', s) for s in egl + queue), 'Original-process diagnostic mismatch')
        result = dict(mode=mode, artifact_sha256=digest, pid=pid, frames=frames, first_save_sha256=SAVE,
                      egl_bad_surface_records=len(egl), buffer_queue_abandoned_records=len(queue))
        if mode == 'normal':
            require(not any('android/' + n in names for n in ('active-battle-receipt.json','resume-auto.json','resume-manual.json','battle-resumed.png')), 'Failed run incorrectly has completed receipts')
            result.update(runtime_pass=False, resume_checkpoints=False, network_snapshots_verified=0)
        else:
            receipt = obj('active-battle-receipt.json')
            require(receipt['schema'] == 5 and receipt['status'] == 'PASS' and receipt['physical_phone'] is False and receipt['original_pid'] == pid and receipt['cold_pid'] == '6015' and receipt['apk_sha256'] == APK, 'Offline receipt mismatch')
            require(sha(read('battle-resumed.png')) == frames[-1]['sha256'], 'Accepted frame mismatch')
            require(all(sha(read(n)) == SAVE for n in ('resume-auto.json','resume-manual.json')), 'Resume checkpoint mismatch')
            for name, expected in receipt['focus'].items():
                require(sha(read(name)) == expected, 'Focus receipt hash mismatch')
            for name, expected in receipt['checkpoints'].items():
                require(sha(read(name + '.json')) == expected, 'Checkpoint receipt hash mismatch')
            require(receipt['network']['mode'] == 'offline', 'Offline profile mismatch')
            snapshots = receipt['network']['snapshots']
            for name, expected in snapshots.items():
                n = 'network-' + name + '.json'
                require(sha(read(n)) == expected, 'Network receipt hash mismatch')
                snap = obj(n)
                require(snap['airplane'] == 'enabled' and snap['wifi'] == '0' and 'Active default network: none' in snap['connectivity'], 'Offline network not established')
            result.update(runtime_pass=True, resume_checkpoints=True, cold_pid=receipt['cold_pid'],
                          focus_hashes_verified=len(receipt['focus']), checkpoint_hashes_verified=len(receipt['checkpoints']), network_snapshots_verified=len(snapshots))
        return result


def compare(normal, offline):
    a, b = audit(normal, 'normal'), audit(offline, 'offline')
    return dict(schema=1, scope='exact_archived_surface_comparison_only', source_commit=SOURCE, apk_sha256=APK,
                normal=a, offline=b, matching_egl_diagnostic_counts=True,
                network_causality_proven=False, release_certified=False, physical_certified=False)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('Usage: audit_combined_surface_pair.py NORMAL.zip OFFLINE.zip')
    print(json.dumps(compare(*sys.argv[1:]), indent=2))
