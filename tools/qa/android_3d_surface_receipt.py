"""Read role-specific, measured Android QA receipts; no device approval.

For the reconciled four-tab receipt candidate only. Never interpret an old
unqualified HUD receipt as proof of the live 3D overlay. Native measurement
changes, explicit hide/unavailable records and conflicting surfaces invalidate
otherwise plausible geometry. Command touch authority comes from actual clipped
button allocations, not a screenshot template or a fixed desktop anchor.
"""
import json
import math
import re

NATIVE = re.compile(r'I/TARVOKA_SAFE_INSETS\s*\(\s*([1-9][0-9]*)\): (1(?:,-?\d+){8})')
GODOT = re.compile(r'[VDIWEAF]/godot\s*\(\s*([1-9][0-9]*)\): (TARVOKA_SAFE_HUD_3D_UNAVAILABLE|TARVOKA_SAFE_HUD_3D_HIDDEN|TARVOKA_SAFE_HUD_3D|TARVOKA_SAFE_COMMAND_UNAVAILABLE|TARVOKA_SAFE_COMMAND_INVALID|TARVOKA_SAFE_COMMAND|TARVOKA_SAFE_HUD)(?: (.+))?', re.I)
SNAPSHOT = '1,0,0,2280,1080,0,0,2280,1014'
VIEWPORT = [0, 0, 1520, 720]
SAFE_PHYSICAL = [0, 0, 2280, 1006]
MARGIN_PHYSICAL = [8, 8, 2272, 1006]


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique_json(raw):
    def pairs(items):
        out = {}
        for key, value in items:
            need(key not in out, 'Duplicate receipt key: ' + key)
            out[key] = value
        return out
    def invalid(value):
        raise ValueError('Nonfinite receipt value: ' + value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=invalid)


def latest(log, pid, surface):
    need(isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid receipt PID')
    need(surface in ('3d', 'command'), 'Unknown surface')
    native = None
    current = {}
    for line in log.splitlines():
        n = NATIVE.fullmatch(line)
        g = GODOT.fullmatch(line)
        if n:
            need(n[1] == pid, 'Foreign native receipt PID')
            if native != n[2]:
                current.clear()
            native = n[2]
        elif g:
            need(g[1] == pid, 'Foreign surface receipt PID')
            tag, raw = g[2].upper(), g[3]
            if tag == 'TARVOKA_SAFE_HUD':
                continue  # 2D widgets may still exist behind the actual 3D view.
            kind = 'command' if 'COMMAND' in tag else '3d'
            if tag.endswith(('_HIDDEN', '_UNAVAILABLE', '_INVALID')):
                need(raw is None, 'Unexpected invalidation payload')
                current.pop(kind, None)
                continue
            need(raw is not None and native is not None, 'Surface lacks a native measurement')
            row = unique_json(raw)
            need(isinstance(row, dict) and row.get('snapshot') == native, 'Surface not bound to current native measurement')
            expected = {'snapshot', 'viewport', 'safe', 'controls', 'hud'} if kind == '3d' else {'screen', 'snapshot', 'viewport', 'safe', 'root', 'tabs', 'tab', 'controls'}
            need(set(row) == expected and (kind == '3d' or row['screen'] == 'command'), 'Wrong surface schema')
            if kind == 'command':
                need(type(row['tab']) is int and 0 <= row['tab'] <= 3, 'Wrong command tab identity')
            current[kind] = row
        elif re.search(r"(?:/godot|/TARVOKA_SAFE_INSETS)\s*\(", line, re.I) and re.search(r"TARVOKA_SAFE_(?:HUD_3D|COMMAND|INSETS)", line, re.I):
            raise ValueError("Malformed measured receipt")
    need(native == SNAPSHOT and set(current) == {surface}, 'Missing or conflicting current measured surface')
    return current[surface]


def mapped(rect):
    need(isinstance(rect, list) and len(rect) == 4 and all(type(x) in (int, float) and math.isfinite(x) and abs(x) < 100000 for x in rect), 'Malformed logical rectangle')
    x, y, w, h = rect
    need(w > 0 and h > 0, 'Empty logical rectangle')
    return [1.5*x, 1.5*y, 1.5*(x+w), 1.5*(y+h)]


def encloses(a, b, tol=.05):
    return all(a[i]-tol <= b[i] if i < 2 else b[i] <= a[i]+tol for i in range(4))


def intersect(*rects):
    return [max(r[0] for r in rects), max(r[1] for r in rects), min(r[2] for r in rects), min(r[3] for r in rects)]


def hud_geometry(row, navigation_rect, target, point=None):
    """Validate an actual measured 3D HUD rectangle, not a legacy 2D anchor."""
    need(isinstance(row, dict) and set(row) == {'snapshot','viewport','safe','hud','controls'}, 'Wrong 3D HUD schema')
    need(row['snapshot'] == SNAPSHOT and row['viewport'] == VIEWPORT and navigation_rect == [0,1014,2280,1080], 'Wrong calibrated HUD geometry')
    safe, hud = mapped(row['safe']), mapped(row['hud'])
    need(encloses(safe, SAFE_PHYSICAL) and encloses(SAFE_PHYSICAL,safe), 'Wrong measured safe geometry')
    need(encloses(safe,hud), 'HUD exceeds safe rectangle')
    controls = row['controls']
    need(isinstance(controls, dict) and target in controls, 'Missing measured HUD target')
    bounds = mapped(controls[target])
    need(encloses(hud,bounds), 'HUD control outside allocation')
    hit = intersect(bounds,hud,safe,MARGIN_PHYSICAL)
    need(hit[2]-hit[0] >= 44 and hit[3]-hit[1] >= 44, 'HUD target not safely reachable')
    for name, rect in controls.items():
        if name != target:
            overlap = intersect(hit,mapped(rect))
            need(overlap[2] <= overlap[0] or overlap[3] <= overlap[1], 'Ambiguous overlapping HUD targets')
    if point is not None:
        need(isinstance(point,(list,tuple)) and len(point)==2 and all(type(v) is int for v in point), 'Malformed HUD tap')
        need(hit[0] <= point[0] < hit[2] and hit[1] <= point[1] < hit[3], 'Tap misses measured HUD target')
    return hit


def command_geometry(row, navigation_rect, target, point=None):
    need(target in ('save', 'resume') and row.get('screen') == 'command', 'Wrong command control identity')
    need(row.get('snapshot') == SNAPSHOT and row.get('viewport') == VIEWPORT and navigation_rect == [0, 1014, 2280, 1080], 'Command surface differs from calibrated device')
    need(type(row.get('tab')) is int and row['tab'] == 0, 'Save/resume authority requires the battle tab')
    safe = mapped(row['safe']); root = mapped(row['root']); tabs = mapped(row['tabs'])
    need(encloses(safe, tabs) and encloses(root, tabs), 'Command tabs exceed measured bounds')
    need(encloses(safe, SAFE_PHYSICAL) and encloses(SAFE_PHYSICAL, safe), 'Wrong command safe geometry')
    need(encloses([0, 0, 2280, 1080], root), 'Command root exceeds viewport')
    controls = row['controls']
    need(isinstance(controls, dict) and set(controls) == {'save', 'resume'}, 'Wrong command control roster')
    hits = {}
    for name, data in controls.items():
        need(isinstance(data, dict) and set(data) == {'rect', 'clip', 'scroll', 'disabled'} and type(data['scroll']) is bool and type(data['disabled']) is bool, 'Wrong command control receipt')
        bounds, clip = mapped(data['rect']), mapped(data['clip'])
        need(encloses(root, clip), 'Clip escapes command root')
        hit = intersect(bounds, clip, safe, MARGIN_PHYSICAL)
        need(hit[2]-hit[0] >= 44 and hit[3]-hit[1] >= 44, 'Command control not safely reachable')
        hits[name] = hit
    overlap = intersect(*hits.values())
    need(overlap[2] <= overlap[0] or overlap[3] <= overlap[1], 'Ambiguous overlapping command targets')
    need(not controls[target]['disabled'], 'Command control disabled')
    hit = hits[target]
    if point is not None:
        need(isinstance(point, (list, tuple)) and len(point) == 2 and all(type(v) is int for v in point), 'Malformed command tap')
        need(hit[0] <= point[0] < hit[2] and hit[1] <= point[1] < hit[3], 'Tap misses measured command control')
    return hit
