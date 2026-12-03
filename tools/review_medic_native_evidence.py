"""Compare native medical revisions, localized changes and exact resource budgets."""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

from review_medic_evidence import need, parse, png_rows
from review_m01_evidence import png_size

PREFIX = 'infantry-v2/'
PHASES = {f'v87_medic_service_{p}.png' for p in (15, 50, 85)}
ATTENTION_PHASES = {f'v88_medic_attention_{p}.png' for p in (15, 50, 85)}
NECK_PHASES = {f'v89_medic_neck_{v}.png' for v in ('rest', 'service_profile', 'service_rear')}
WAIST_PHASES = {f'v90_medic_waist_{v}.png' for v in ('work', 'run', 'capture')}
FACE_PHASES = {f'v91_medic_face_{side}.png' for side in (0, -1, 1)}
EAR_PHASES = {f'v92_medic_ear_{side}.png' for side in (-1, 1)}
CLEARANCE_PHASES = {f'v93_medic_{view}_{side}.png' for view in ('clear_ear', 'legacy_occlusion')
                    for side in (-1, 1)}
REVISIONS = {'V87': (300, 303, PHASES), 'V88': (303, 306, ATTENTION_PHASES),
             'V90': (306, 312, NECK_PHASES | WAIST_PHASES),
             'V91': (312, 315, FACE_PHASES), 'V92': (315, 317, EAR_PHASES),
             'V93': (317, 321, CLEARANCE_PHASES)}
LINEUPS = {'v15_six_official_front.png', 'v15_six_official_rear.png'}
# Actual 840x700 formation: medic is fifth from left (x=606).
# The upper rectangle covers head/neck only, not neighboring units or torso.
MASKS = {'V90': (560, 250, 655, 438), 'V91': (574, 250, 640, 310), 'V92': (574, 250, 640, 310), 'V93': (574, 250, 640, 310)}

ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces',
          'active_material_resources', 'active_albedo_normal_textures',
          'decoded_texture_bytes')
KEYS = {f'{r}:{f}:{lod}' for r in ROLES for f in range(8) for lod in (8, 13)}
TACTICAL = {f'v3_tactical_{r}_f0.png' for r in ROLES}
V1_PREFIX = 'infantry-v1/'
V1_NAMES = {f'infantry_{r}_f0.png' for r in ROLES} | {f'infantry_line_f{f}.png' for f in range(1, 8)}
V1_MEDIC = 'infantry_infantry_medic_f0.png'
# The V1-named harness uses Models.build(..., true, 13), i.e. the
# current detailed sculpt, not the historic V1-only viewer toggle.
V1_HEAD_ROI = (348, 160, 452, 213)


def outside_lineup_digest(data, rect):
    """Hash every decoded pixel outside a fixed medical-only rectangle."""
    x0, y0, x1, y1 = rect
    need(png_size(data) == (840, 700) and 0 <= x0 < x1 <= 840 and 0 <= y0 < y1 <= 700,
         'invalid lineup dimensions or mask')
    h = hashlib.sha256()
    for y, (row, bpp) in enumerate(png_rows(data)):
        h.update(bytes([bpp]))
        if y0 <= y < y1:
            h.update(row[:x0*bpp])
            h.update(row[x1*bpp:])
        else:
            h.update(row)
    return h.hexdigest()


# Fixed same-angle V93 native macro: inclusive observed bounds x347..492,
# y305..453, with an eight-pixel guard band. No changes outside it are allowed.
CLEARANCE_ROI = (339, 297, 501, 462)


def opaque_rgb(row, bpp):
    if bpp == 3:
        return row
    need(bpp == 4 and all(v == 255 for v in row[3::4]), 'transparent clearance macro')
    rgb = bytearray(len(row)//4*3)
    rgb[0::3], rgb[1::3], rgb[2::3] = row[0::4], row[1::4], row[2::4]
    return rgb


def v1_frames(path):
    """Read all 17 current-constructor frames from the V1-named harness."""
    with zipfile.ZipFile(path) as z:
        infos = [i for i in z.infolist() if i.filename.startswith(V1_PREFIX) and i.filename.endswith('.png')]
        names = [i.filename[len(V1_PREFIX):] for i in infos]
        need(len(names) == len(V1_NAMES) and set(names) == V1_NAMES, 'wrong V1 harness frame set')
        result = {}
        for name, info in zip(names, infos):
            need(0 < info.file_size <= 16*1024*1024, 'invalid V1 harness PNG entry')
            data = z.read(info)
            need(png_size(data) == (800, 640), 'wrong V1 harness PNG dimensions')
            result[name] = data
        return result


def compare_v1_scope(old, new):
    """Permit the medical head change only, in the current-build harness."""
    need(set(old) == set(new) == V1_NAMES, 'wrong V1 harness frame set')
    need(all(old[n] == new[n] for n in V1_NAMES - {V1_MEDIC}), 'non-medical V1 harness PNG changed')
    x0, y0, x1, y1 = V1_HEAD_ROI
    need(png_size(old[V1_MEDIC]) == png_size(new[V1_MEDIC]) == (800, 640), 'wrong V1 harness PNG dimensions')
    changed = 0
    for y, (left, right) in enumerate(zip(png_rows(old[V1_MEDIC]), png_rows(new[V1_MEDIC]), strict=True)):
        a, b = opaque_rgb(*left), opaque_rgb(*right)
        if y0 <= y < y1:
            need(a[:x0*3] == b[:x0*3] and a[x1*3:] == b[x1*3:], 'V1 harness change outside medical head')
            changed += sum(a[i:i+3] != b[i:i+3] for i in range(x0*3, x1*3, 3))
        else:
            need(a == b, 'V1 harness change outside medical head')
    need(changed > 0, 'V1 harness medical head unchanged')
    return {'frames': len(V1_NAMES), 'identical_nonmedical_pngs': len(V1_NAMES)-1,
            'medical_head_changed_pixels': changed, 'medical_head_roi': list(V1_HEAD_ROI),
            'historic_v1_viewer_certified': False}


def clearance_pair(clear, blocked, side):
    """Require a substantial, localized change in same-angle opaque RGB macros."""
    need(png_size(clear) == png_size(blocked) == (840, 700), 'wrong clearance macro dimensions')
    x0, y0, x1, y1 = CLEARANCE_ROI
    need(type(side) is int and side in (-1, 1), 'invalid clearance profile')
    # Fixed native camera and cyan ring material, measured in both profiles.
    cx, cy = (410 if side == -1 else 429), 367
    cyan = [[0]*4 for _ in range(2)]
    hashes = [hashlib.sha256(), hashlib.sha256()]
    changed = 0
    for y, (left, right) in enumerate(zip(png_rows(clear), png_rows(blocked), strict=True)):
        a, b = opaque_rgb(*left), opaque_rgb(*right)
        hashes[0].update(a)
        hashes[1].update(b)
        if y0 <= y < y1:
            need(a[:x0*3] == b[:x0*3] and a[x1*3:] == b[x1*3:], 'clearance changes outside ear region')
            changed += sum(a[i:i+3] != b[i:i+3] for i in range(x0*3, x1*3, 3))
            for counts, row in zip(cyan, (a, b)):
                for x in range(x0, x1):
                    r, g, blue = row[x*3:x*3+3]
                    if g-r >= 45 and blue-r >= 45 and g >= 130 and blue >= 150 and abs(g-blue) <= 50:
                        counts[2*(y >= cy) + (x >= cx)] += 1
        else:
            need(a == b, 'clearance changes outside ear region')
    need(changed >= 10000, 'insufficient visible clearance change')
    need(min(cyan[0]) >= 200, 'clearance ring missing from a clear quadrant')
    need(min(cyan[1][:2]) >= 100 and cyan[1][2:] == [0, 0],
         'legacy control must retain upper arc and occlude lower ring')
    return tuple(h.hexdigest() for h in hashes), changed


def archive(path, count, revision=None):
    with zipfile.ZipFile(path) as z:
        names = [i.filename for i in z.infolist()]
        need(len(names) == len(set(names)), 'duplicate ZIP entries')
        frames, lineups, macros = {}, {}, {}
        for info in z.infolist():
            if not info.filename.startswith(PREFIX) or not info.filename.endswith('.png'):
                continue
            name = info.filename[len(PREFIX):]
            need('/' not in name and 0 < info.file_size <= 16*1024*1024, 'invalid native PNG entry')
            data = z.read(info)
            need(png_size(data) == (840, 700), f'wrong native PNG dimensions: {name}')
            frames[name] = hashlib.sha256(data).hexdigest()
            if revision == 'V93' and name in CLEARANCE_PHASES:
                macros[name] = data
            if revision in MASKS and name in LINEUPS:
                lineups[name] = outside_lineup_digest(data, MASKS[revision])
        need(len(frames) == count, f'expected {count} native family PNGs, found {len(frames)}')
        if revision == 'V93' and count == REVISIONS['V93'][1]:
            need(set(macros) == CLEARANCE_PHASES, 'missing V93 clearance macro')
            hashes = []
            for side in (-1, 1):
                pair, _ = clearance_pair(macros[f'v93_medic_clear_ear_{side}.png'],
                                         macros[f'v93_medic_legacy_occlusion_{side}.png'], side)
                hashes.extend(pair)
            need(len(set(hashes)) == 4, 'duplicate decoded V93 clearance macros')
        info = z.getinfo(PREFIX+'family-performance.json')
        need(0 < info.file_size <= 4*1024*1024, 'invalid resource report size')
        report = parse(z.read(info))
        need(type(report.get('schema')) is int and report['schema'] == 1 and
             type(report.get('configurations')) is int and report['configurations'] == 160,
             'wrong resource report schema or configuration count')
        rows = report['models']
        need(isinstance(rows, dict) and set(rows) == KEYS, 'wrong role/faction/LOD set')
        states = {}
        for key, row in rows.items():
            role, f, lod = key.split(':')
            need(row.get('role') == role and type(row.get('faction')) is int and row['faction'] == int(f) and
                 type(row.get('lod')) is int and row['lod'] == int(lod), f'wrong model identity: {key}')
            need(all(type(row.get(k)) is int and row[k] >= 0 for k in FIELDS), f'invalid resource values: {key}')
            need(all(row[k] > 0 for k in FIELDS[:4]), f'empty model resources: {key}')
            states[key] = tuple(row[k] for k in FIELDS)
        if revision in MASKS:
            need(set(lineups) == LINEUPS, 'missing medical formation evidence')
        return frames, states, lineups


def compare(old, new, revision='V87'):
    need(revision in REVISIONS, 'unsupported native revision')
    old_count, new_count, phases = REVISIONS[revision]
    a, states_a = old[:2]
    b, states_b = new[:2]
    need(len(a) == old_count and len(b) == new_count and set(b)-set(a) == phases and set(a) <= set(b),
         f'historical frames missing or {revision} phase set incorrect')
    need(len({b[n] for n in phases}) == len(phases) and not any(b[n] in a.values() for n in phases),
         f'duplicate {revision} phase or reused historical frame')
    if revision == 'V88':
        need(PHASES <= set(a) and all(a[n] != b[n] for n in PHASES),
             'V88 must update each original V87 service phase')
    need(set(states_a) == set(states_b) == KEYS, 'wrong configuration set')
    equal_values = 0
    for key in KEYS:
        before, after = states_a[key], states_b[key]
        if revision in ('V91', 'V92', 'V93') and key.startswith('infantry_medic:') and key.endswith(':13'):
            delta = tuple(y-x for x,y in zip(before,after))
            expected = {'V91': (720,8,8,4,0,0), 'V92': (552,2,2,0,0,0),
                        'V93': (-348,-3,-3,-3,0,0)}[revision]
            need(delta == expected, f'wrong exact {revision} face resource delta: {key}: {delta}')
        else:
            need(before == after, f'native resource regression: {key}')
        equal_values += sum(x==y for x,y in zip(before,after))
    if revision == 'V93':
        need(TACTICAL <= set(a) and TACTICAL <= set(b), 'missing tactical LOD8 PNGs')
        need(all(a[n] == b[n] for n in TACTICAL), 'tactical LOD8 PNG changed')
    changed = sorted(n for n in a if a[n] != b[n])
    medical = [n for n in changed if 'medic' in n]
    formation = [n for n in changed if n in LINEUPS]
    allowed = set(medical) | (set(formation) if revision in MASKS else set())
    need(medical and set(changed) == allowed, 'unchanged medical pose or non-medical PNG changed')
    if revision in MASKS:
        need(len(old)==3 and len(new)==3 and set(old[2])==set(new[2])==LINEUPS,
             'missing masked lineup receipts')
        need(old[2] == new[2], 'non-medical pixels changed outside fixed medical formation rectangle')
    return {'baseline_frames':len(a), 'candidate_frames':len(b), 'retained_names':len(a),
            'added_phases':sorted(phases), 'changed_medical_pngs':medical,
            'changed_formation_pngs':formation, 'formation_checked':revision in MASKS,
            'configurations':len(states_a), 'equal_resource_values':equal_values,
            'identical_tactical_pngs':len(TACTICAL) if revision == 'V93' else None,
            'timing_compared':False, 'art_approved':False}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('baseline', type=Path)
    ap.add_argument('candidate', type=Path)
    ap.add_argument('--revision', choices=REVISIONS, default='V87')
    a = ap.parse_args()
    old_count, new_count, _ = REVISIONS[a.revision]
    result = compare(archive(a.baseline, old_count, a.revision), archive(a.candidate, new_count, a.revision), a.revision)
    if a.revision == 'V93':
        result['current_build_v1_harness'] = compare_v1_scope(v1_frames(a.baseline), v1_frames(a.candidate))
    print(json.dumps(result, indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
