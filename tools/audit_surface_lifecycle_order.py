"""Replay original-process log ordering for the two exact combined-candidate Surface archives.
Log order is not a cross-thread happens-before guarantee. Never certify release or infer network causality.
"""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

PINS = {
    'normal': ('828cf978887b4822a3dde65fe0525067e087860346fc7d5af692a2e5289f3185', 138, '5126', 'after', 2, 1),
    'offline': ('c2f54229a61c11096df7b9b9d4f0d776570a87d724d2972fbfd80b59b828c689', 200, '4808', 'before', 15, 0),
}
SOURCE = '316bf5bba4decab83ae7ad96eca7dca09daade0e'
APK = '934cb1d239df2a6fa656419833c52bfe7cd1e589fec6ecadf3f3a47a44c1dccf'
COMPONENT = 'com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def timeline(log, pid):
    need(re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid PID')
    row = re.compile(r'^[VDIWEAF]/([^\(]+)\(\s*' + pid + r'\):\s*(.*)$')
    events = []
    fragments = []
    for index, line in enumerate(log.splitlines(), 1):
        m = row.fullmatch(line)
        if not m:
            continue
        tag, msg = m.group(1).strip(), m.group(2)
        match = re.fullmatch(r'On(Start|Resume|Pause|Stop): (GodotFragment\{[0-9a-f]+\} \([^\n]+\))', msg) if tag == 'Godot' else None
        kind = None
        if match:
            kind = match.group(1).lower()
            fragments.append(match.group(2))
        elif tag == 'BufferQueueProducer' and 'BufferQueue has been abandoned' in msg and COMPONENT in msg:
            kind = 'queue_abandoned'
        elif tag == 'EGL_emulation' and 'EGL_BAD_SURFACE' in msg:
            kind = 'egl_bad_surface'
        elif tag == 'GLThread' and 'eglSwapBuffers failed: EGL_BAD_SURFACE' in msg:
            kind = 'glthread_bad_surface'
        elif tag == 'GLSurfaceView' and '!readyToDraw()' in msg:
            kind = 'not_ready_to_draw'
        elif tag == 'EGL_emulation' and msg.startswith('app_time_stats:'):
            kind = 'egl_stats'
        elif tag == 'godot' and 'USER ERROR: Condition "!is_inside_tree()" is true.' in msg:
            kind = 'node_outside_tree'
        if kind:
            events.append({'line': index, 'kind': kind})
    lifecycle = [e for e in events if e['kind'] in ('start','resume','pause','stop')]
    need([e['kind'] for e in lifecycle] == ['start','resume','pause','stop','start','resume'] and len(set(fragments)) == 1, 'Unexpected lifecycle/fragment chronology')
    pause, stop, resume = lifecycle[2]['line'], lifecycle[3]['line'], lifecycle[5]['line']
    surface = [e for e in events if e['kind'] in ('queue_abandoned','egl_bad_surface','glthread_bad_surface')]
    need([e['kind'] for e in surface] == ['queue_abandoned','egl_bad_surface','glthread_bad_surface'] and all(e['line'] > stop for e in surface), 'Unexpected surface chronology')
    phases = {'before' if e['line'] < resume else 'after' for e in surface}
    need(len(phases) == 1, 'Surface errors straddle resume')
    not_ready = [e for e in events if e['kind'] == 'not_ready_to_draw' and e['line'] > resume]
    node_errors = [e for e in events if e['kind'] == 'node_outside_tree']
    need(len(node_errors) == 1 and node_errors[0]['line'] < pause, 'Node warning chronology changed')
    return dict(lifecycle=lifecycle, surface_errors=surface, surface_phase_relative_to_final_resume=next(iter(phases)),
                not_ready_to_draw_after_resume=not_ready, egl_stats_after_resume=sum(e['kind'] == 'egl_stats' and e['line'] > resume for e in events),
                node_outside_tree_before_pause=node_errors, same_fragment=True)


def audit(path, mode):
    digest, count, pid, phase, stats, ready = PINS[mode]
    need(sha(Path(path).read_bytes()) == digest, 'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) == count and z.testzip() is None, 'Inventory/CRC mismatch')
        need(z.read('source_commit.txt').decode().strip() == SOURCE, 'Source mismatch')
        need(z.read('apk.sha256').decode().split() == [APK,'TARVOKA-playable-emulator-qa.apk'], 'APK receipt mismatch')
        def read(name): return z.read('android/' + name).decode().strip()
        need(read('initial-pid.txt') == read('resume-pid.txt') == pid, 'PID receipt mismatch')
        need(read('network-mode.txt') == mode and read('device-sdk.txt') == '33' and read('device-abis.txt') == 'x86_64', 'Profile mismatch')
        launch = read('resume-launch.txt')
        need('LaunchState: HOT' in launch and 'Status: ok' in launch and 'Activity: ' + COMPONENT in launch, 'Resume launch receipt mismatch')
        result = timeline(read('final-logcat.txt'), pid)
        need(result['surface_phase_relative_to_final_resume'] == phase and result['egl_stats_after_resume'] == stats and len(result['not_ready_to_draw_after_resume']) == ready, 'Historical ordering mismatch')
        return dict(mode=mode, archive_sha256=digest, pid=pid, **result)


def compare(normal, offline):
    return dict(schema=1, scope='archived log order only; not monotonic timestamps or thread synchronization proof', source_commit=SOURCE, apk_sha256=APK, trials=[audit(normal,'normal'),audit(offline,'offline')], network_causality_proven=False, root_cause_proven=False, release_certified=False)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('Usage: audit_surface_lifecycle_order.py NORMAL.zip OFFLINE.zip')
    print(json.dumps(compare(sys.argv[1],sys.argv[2]),indent=2))
