"""Exact active-battle lifecycle contract for disposable 3D Android QA.

No Android access here. The adapter supplies real captures and saves; the
contract and replay never imply visual, physical-device or release approval.
"""
import hashlib
import json
from pathlib import Path
import re

ACTIONS = ('home', 'end_initial', 'menu_after_first', 'save', 'resume',
           'end_after_first', 'home_relaunch', 'end_relaunch')
STATES = {'first': 'after_first', 'manual': 'after_first',
          'second': 'after_second', 'third': 'after_third'}
CHECKPOINTS = {
    'command-auto': 'first', 'saved-auto': 'first',
    'saved-manual': 'manual', 'pre-background-auto': 'first', 'pre-background-manual': 'manual',
    'resumed-auto': 'first', 'resumed-manual': 'manual',
    'second-manual': 'manual', 'stopped-auto': 'second', 'stopped-manual': 'manual',
    'cold-auto': 'second', 'cold-manual': 'manual', 'cold-entered-auto': 'second',
    'cold-entered-manual': 'manual', 'third-manual': 'manual',
}
FALSE_FLAGS = ('runtime_approved', 'visual_approved', 'physical_device_approved',
               'production_approved')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def parse(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'Duplicate JSON key: ' + key)
            result[key] = value
        return result
    def invalid(value):
        raise ValueError('Non-finite JSON: ' + value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=invalid)


def check_reference(ref):
    need(isinstance(ref, dict) and set(ref) == {'schema', 'battle_view', 'canvas',
         'physical', 'points', 'initial', *STATES.values()}, 'Wrong active reference fields')
    need(type(ref['schema']) is int and ref['schema'] == 1 and ref['battle_view'] == '3d'
         and ref['canvas'] == [1520, 720] and ref['physical'] == [2280, 1080], 'Wrong 3D geometry')
    need(isinstance(ref['points'], dict) and set(ref['points']) == set(ACTIONS), 'Wrong action roster')
    for name, point in ref['points'].items():
        need(isinstance(point, list) and len(point) == 2 and all(type(v) in (int, float) and 0 < v < 1 for v in point), 'Invalid point: ' + name)
        x, y = 2280 * point[0], 1080 * point[1]
        need(8 <= round(x) < 2272 and 8 <= round(y) < 1006, 'Unsafe point: ' + name)
    states = [ref[k] for k in ('initial', 'after_first', 'after_second', 'after_third')]
    need(all(isinstance(s, dict) and type(s.get('version')) is int and s['version'] == 1
             and type(s.get('faction')) is int and s['faction'] == 0
             and type(s.get('winner')) is int and s['winner'] == -1
             and isinstance(s.get('units'), list) and s['units'] for s in states), 'Invalid active state')
    need(all(a != b for i, a in enumerate(states) for b in states[i+1:]), 'Repeated reference state')


def run(device, ref):
    check_reference(ref)
    states = {}
    checkpoints = {}
    def action(name, pid):
        device.action(name, pid, ref['points'][name])
    def save(name, slot):
        raw = device.wait_save(slot, name, ref[STATES[name]])
        need(parse(raw) == ref[STATES[name]], 'Wrong actual save: ' + name)
        states[name] = raw
    def preserve(name, slot):
        expected = states[CHECKPOINTS[name]]
        raw = device.checkpoint(slot, name)
        need(raw == expected, 'Save bytes changed: ' + name)
        checkpoints[name] = sha(raw)
    original = device.launch('initial')
    action('home', original)
    # Main enables autosave after creating the fresh board. A pristine
    # installation has no checkpoint until the first committed turn.
    device.manual_absent('initial')
    action('end_initial', original)
    save('first', 'auto')
    action('menu_after_first', original)
    preserve('command-auto', 'auto')
    device.manual_absent('command')
    action('save', original)
    save('manual', 'manual')
    preserve('saved-auto', 'auto')
    preserve('saved-manual', 'manual')
    action('resume', original)
    preserve('pre-background-auto', 'auto')
    preserve('pre-background-manual', 'manual')
    need(device.background_resume(original) == original, 'Background changed PID')
    preserve('resumed-auto', 'auto')
    preserve('resumed-manual', 'manual')
    action('end_after_first', original)
    save('second', 'auto')
    preserve('second-manual', 'manual')
    device.stop()
    preserve('stopped-auto', 'auto')
    preserve('stopped-manual', 'manual')
    cold = device.launch('cold')
    need(cold != original, 'Cold launch reused PID')
    preserve('cold-auto', 'auto')
    preserve('cold-manual', 'manual')
    action('home_relaunch', cold)
    preserve('cold-entered-auto', 'auto')
    preserve('cold-entered-manual', 'manual')
    action('end_relaunch', cold)
    save('third', 'auto')
    preserve('third-manual', 'manual')
    need(set(checkpoints) == set(CHECKPOINTS), 'Missing checkpoint')
    terminal = device.finish(cold)
    return dict(status='ACTIVE_CALIBRATION_COLLECTED_NOT_CERTIFIED', original_pid=original,
                cold_pid=cold, states={k: sha(v) for k, v in states.items()},
                checkpoints=checkpoints, terminal=terminal, **dict.fromkeys(FALSE_FLAGS, False))


def replay_saves(root, ref, receipt):
    check_reference(ref)
    root = Path(root)
    need(receipt['status'] == 'ACTIVE_CALIBRATION_COLLECTED_NOT_CERTIFIED'
         and all(receipt[k] is False for k in FALSE_FLAGS), 'Unsupported approval')
    pids = [receipt[k] for k in ('original_pid', 'cold_pid')]
    need(all(isinstance(p, str) and re.fullmatch('[1-9][0-9]*', p) for p in pids)
         and pids[0] != pids[1], 'Wrong PID boundary')
    need(set(receipt['states']) == set(STATES) and set(receipt['checkpoints']) == set(CHECKPOINTS), 'Wrong receipt roster')
    need({p.name for p in root.glob('state-*.json')} == {'state-' + k + '.json' for k in STATES}, 'Wrong state file roster')
    need({p.name for p in root.glob('checkpoint-*.json')} == {'checkpoint-' + k + '.json' for k in CHECKPOINTS}, 'Wrong checkpoint file roster')
    raws = {}
    for name, state in STATES.items():
        raw = (root / ('state-' + name + '.json')).read_bytes()
        need(parse(raw) == ref[state] and sha(raw) == receipt['states'][name], 'Wrong committed state: ' + name)
        raws[name] = raw
    for name, state in CHECKPOINTS.items():
        raw = (root / ('checkpoint-' + name + '.json')).read_bytes()
        need(raw == raws[state] and sha(raw) == receipt['checkpoints'][name], 'Wrong checkpoint: ' + name)
    for phase in ('initial', 'command'):
        listing = (root / ('manual-absent-' + phase + '.txt')).read_text().splitlines()
        bases = ['tarvoka_battle_v1.json']
        if phase == 'initial':
            bases.append('tarvoka_autosave_v1.json')
        else:
            need('tarvoka_autosave_v1.json' in listing, 'Missing committed autosave')
        need(not set(listing) & {base + suffix for base in bases for suffix in ('', '.bak', '.tmp')}, 'Unexpected save: ' + phase)
    return dict(status='ACTIVE_SAVE_REPLAY_ONLY', states=receipt['states'], checkpoints=receipt['checkpoints'], **dict.fromkeys(FALSE_FLAGS, False))
