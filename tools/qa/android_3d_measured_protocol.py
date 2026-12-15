"""Measured 3D input authority, opt-in for the separate receipt candidate.

The old immutable admission remains historical. Never accept its APK as
proof of the new protocol; repin admission only after native validation.
"""
import re
from types import SimpleNamespace
import android_3d_surface_receipt as surface

SOURCE = '0e987317515f89b6460c8a0ea43274913d74159d'
TREE = '69866b2dcd5c69d63b84687a8e5938a62bd54672'
MODE = 'MEASURED_3D_V1'


def require_candidate(admitted):
    surface.need(admitted.get('source_commit') == SOURCE and admitted.get('source_tree') == TREE,
                 'Measured input protocol requires the exact new receipt candidate; old APK is not eligible')


def require_mode(admitted, measured, receipt=None):
    surface.need(type(measured) is bool, 'Invalid measured protocol mode')
    if measured:
        require_candidate(admitted)
    else:
        surface.need(admitted.get('source_commit') != SOURCE,
                     'Receipt-identity candidate cannot use legacy HUD authority')
    if receipt is not None:
        surface.need(receipt.get('surface_protocol') == (MODE if measured else None),
                     'Calibration protocol mismatch')


def bind_legacy(legacy):
    """Keep the pinned geometry/focus/ADB helpers; replace only HUD identity."""
    qa, menu, phase, back, nav, startup, focus = legacy
    strict = SimpleNamespace(NATIVE=surface.NATIVE, GODOT=surface.GODOT,
                             latest=lambda log, pid: surface.latest(log, pid, '3d'))
    return qa, menu, strict, back, nav, startup, focus


def command(log, pid, bars, name, point=None):
    row = surface.latest(log, pid, 'command')
    targets = ('save', 'resume') if point is None else (name,)
    surface.need(point is None or name in ('save','resume'), 'Wrong measured command action')
    # For a post-navigation sample, require both reachable controls but do
    # not reinterpret the original HUD tap as a command button coordinate.
    hit = {target: surface.command_geometry(row, bars['navigationBars']['rect'], target,
                                            point if target == name else None) for target in targets}
    return row, hit


BACK = re.compile(r'I/TARVOKA_BACK_BRIDGE\s*\(\s*([1-9][0-9]*)\): committed')


def verify_terminal_back(log, original, expected):
    """Do not accept a second callback after the captured cancellation."""
    rows = [line for line in log.splitlines() if 'TARVOKA_BACK_BRIDGE' in line]
    matches = [BACK.fullmatch(line) for line in rows]
    surface.need(len(matches) == expected and all(m and m[1] == original for m in matches),
                 'Unexpected terminal AndroidX Back callback roster')


def history(log, pid, menu):
    result = []
    for line in log.splitlines():
        m = surface.NATIVE.fullmatch(line) or surface.GODOT.fullmatch(line) or menu.MENU.fullmatch(line)
        if m and m[1] == pid:
            result.append(line)
    return result


class History:
    """Bind each action to cumulative same-PID terminal evidence.

    Reject foreign relevant rows in sampled logs, dropped prefixes, rewound
    actions and logs that never appeared in the final raw logcat.
    """
    def __init__(self, terminal, menu, pids):
        self.menu = menu
        self.pids = set(pids)
        self.final = {pid: history(terminal, pid, menu) for pid in self.pids}
        self.previous = {pid: [] for pid in self.pids}
        surface.need(all(self.final.values()), 'Missing terminal surface history')

    def check(self, log, pid):
        surface.need(pid in self.pids, 'Unexpected measured PID')
        for line in log.splitlines():
            m = surface.NATIVE.fullmatch(line) or surface.GODOT.fullmatch(line) or self.menu.MENU.fullmatch(line)
            if m:
                surface.need(m[1] == pid, 'Foreign measured history PID')
        seq = history(log, pid, self.menu)
        surface.need(bool(seq) and seq == self.final[pid][:len(seq)] and
                     seq[:len(self.previous[pid])] == self.previous[pid], 'Measured surface history is stale or not a terminal prefix')
        self.previous[pid] = seq
