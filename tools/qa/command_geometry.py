"""Measured Android command-overlay geometry for the pinned API36 calibration.

A valid receipt complements, never replaces, screenshot and lifecycle evidence.
"""
import json
import re

NATIVE = re.compile(r'I/TARVOKA_SAFE_INSETS\s*\(\s*(\d+)\): (1(?:,-?\d+){8})')
COMMAND = re.compile(r'[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_COMMAND (.+)', re.I)
INVALID = re.compile(r'[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_COMMAND_INVALID', re.I)
SNAPSHOT = '1,0,0,2280,1080,0,0,2280,1014'
KEYS = {'snapshot', 'screen', 'viewport', 'safe', 'root', 'tabs', 'tab', 'controls'}
FULL = (0, 0, 2280, 1080)
SAFE = (0, 0, 2280, 1006)
TARGETS = {'save', 'resume'}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique_json(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'Duplicate command JSON key')
            result[key] = value
        return result
    def invalid(value):
        raise ValueError('Nonfinite command JSON: ' + value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=invalid)


def count(log, pid):
    total = 0
    for line in log.splitlines():
        match = COMMAND.fullmatch(line)
        retired = INVALID.fullmatch(line)
        if match or retired:
            need((match or retired)[1] == str(pid), 'Foreign command PID')
        if match:
            total += 1
    return total


def latest(log, pid):
    native = None
    current = None
    total = 0
    for line in log.splitlines():
        n = NATIVE.fullmatch(line)
        g = COMMAND.fullmatch(line)
        retired = INVALID.fullmatch(line)
        if n or g or retired:
            need((n or g or retired)[1] == str(pid), 'Foreign geometry PID')
        if n:
            # The native adapter logs only a new publication, never an
            # unchanged fresh read. Identical geometry after expiry is a
            # new lease and must be paired with a fresh command receipt.
            current = None
            native = n[2]
        elif retired:
            current = None
        elif g:
            row = unique_json(g[2])
            need(isinstance(row, dict) and set(row) == KEYS, 'Wrong command receipt shape')
            need(native is not None and row['snapshot'] == native, 'Command not bound to native snapshot')
            current = row
            total += 1
    need(current is not None and current['snapshot'] == native, 'No current measured command receipt')
    return {'count': total, 'row': current}


def mapped(rect):
    need(isinstance(rect, list) and len(rect) == 4 and
         all(type(x) in (int, float) and abs(x) < 100000 for x in rect) and
         rect[2] > 0 and rect[3] > 0, 'Invalid command rectangle')
    x, y, w, h = rect
    return (x*1.5, y*1.5, (x+w)*1.5, (y+h)*1.5)


def encloses(outer, inner):
    return all(outer[i]-.05 <= inner[i] if i < 2 else inner[i] <= outer[i]+.05 for i in range(4))


def equal(a, b):
    return encloses(a, b) and encloses(b, a)


def intersect(a, b):
    return (max(a[0], b[0]), max(a[1], b[1]), min(a[2], b[2]), min(a[3], b[3]))


def point_in(point, rect):
    return (isinstance(point, (tuple, list)) and len(point) == 2 and
            all(type(x) in (int, float) for x in point) and
            rect[0] <= point[0] < rect[2] and rect[1] <= point[1] < rect[3])


def checked(receipt, bars, physical=None, control=None):
    row = receipt['row']
    need(set(row) == KEYS and row['screen'] == 'command' and row['snapshot'] == SNAPSHOT and
         row['viewport'] == [0, 0, 1520, 720], 'Wrong command calibration surface')
    need(bars['navigationBars']['rect'] == [0, 1014, 2280, 1080], 'Wrong command navigation area')
    need(equal(mapped(row['root']), FULL) and equal(mapped(row['safe']), SAFE), 'Wrong command root or safe region')
    tabs = mapped(row['tabs'])
    need(encloses(SAFE, tabs), 'Command tabs outside safe area')
    need(type(row['tab']) is int and row['tab'] in range(4), 'Invalid command tab')
    controls = row['controls']
    need(isinstance(controls, dict) and set(controls) <= TARGETS, 'Unexpected command controls')
    if row['tab'] == 0:
        need(set(controls) == TARGETS, 'Missing battle command controls')
    else:
        need(not controls, 'Battle controls on another tab')
    hits = {}
    for name, value in controls.items():
        need(isinstance(value, dict) and set(value) == {'rect', 'clip', 'scroll', 'disabled'} and
             type(value['scroll']) is bool and type(value['disabled']) is bool, 'Invalid command control flags')
        rect, clip = mapped(value['rect']), mapped(value['clip'])
        need(encloses(FULL, clip), 'Invalid command clip')
        hit = intersect(rect, clip)
        if hit[2] <= hit[0] or hit[3] <= hit[1]:
            continue  # Offscreen scroll entries are never dispatch targets.
        need(encloses(SAFE, hit) and encloses(tabs, hit), 'Command control overlaps system area or tabs')
        if not value['scroll']:
            need(equal(rect, hit), 'Clipped fixed command control')
        if not value['disabled'] and hit[2]-hit[0] >= 66-.05 and hit[3]-hit[1] >= 66-.05:
            hits[name] = hit
    if physical is not None:
        need(control in TARGETS and row['tab'] == 0 and control in hits, 'Command control not safely actionable')
        need(point_in(physical, (8, 8, 2272, 1006)) and point_in(physical, hits[control]), 'Tap misses measured command control')
    return hits
