"""Verify TARVOKA M01 native evidence ZIPs and strict resource parity.

Uses only the Python standard library. A passing result verifies archive,
manifest, view dimensions and resource counts; not artistic approval or FPS.
"""
import argparse
import hashlib
import json
import math
import struct
import zipfile
import zlib
from pathlib import Path, PurePosixPath
from urllib.parse import urlsplit, parse_qs

HISTORICAL = {f'patrol_{i}.png' for i in range(16)} | {f'patrol_sink_{i}.png' for i in range(4)}
ROOF = {f'patrol_v18_roof_lod{lod}.png' for lod in (8, 13)}
DAMAGE = {f'patrol_v19_damage_D{stage}.png' for stage in (0, 2, 3)}
SURFACES = {f'patrol_v110_{view}.png' for view in ('port', 'starboard', 'deck')}
FULL = {f'patrol_v111_{view}.png' for view in ('port', 'starboard', 'deck', 'stern')}
HARDWARE = {f'patrol_v112_{v}_lod{lod}.png' for v in ('front', 'aft') for lod in (8, 13)}
ACCESS = {f'patrol_v113_{v}_lod{lod}.png' for v in ('port', 'starboard') for lod in (8, 13)}
EQUIPMENT = {f'patrol_v114_{v}_lod{lod}.png' for v in ('mast', 'bow', 'stern', 'access') for lod in (8, 13)}
FINISH = {f'patrol_v115_{v}_lod{lod}.png' for v in ('lights', 'damage') for lod in (8, 13)}
PLUME = {f'patrol_v116_{side}_D{stage}.png' for side in ('port', 'starboard') for stage in (2, 3)}
LOD13_TRIANGLE_OFFSETS = {'1.12': 512, '1.13': 544, '1.14': 704, '1.15': 768, '1.16': 768, '1.17': 768, '1.18': 768, '1.19': 768, '1.20': 768, '1.21': 768}
VIEWS = {'1.7': HISTORICAL, '1.8': HISTORICAL | ROOF, '1.9': HISTORICAL | ROOF | DAMAGE, '1.10': HISTORICAL | ROOF | DAMAGE | SURFACES, '1.11': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL, '1.12': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL | HARDWARE, '1.13': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL | HARDWARE | ACCESS, '1.14': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL | HARDWARE | ACCESS | EQUIPMENT, '1.15': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL | HARDWARE | ACCESS | EQUIPMENT | FINISH, '1.16': HISTORICAL | ROOF | DAMAGE | SURFACES | FULL | HARDWARE | ACCESS | EQUIPMENT | FINISH | PLUME}
VIEWS['1.17'] = VIEWS['1.16'].copy()
VIEWS['1.18'] = VIEWS['1.17'].copy()
VIEWS['1.19'] = VIEWS['1.18'].copy()
VIEWS['1.20'] = VIEWS['1.19'].copy()
VIEWS['1.21'] = VIEWS['1.20'].copy()
WORKLOAD = ('workload.json', 'workload_lod6.json')
FIELDS = {'faction', 'lod', 'damage', 'allocated_meshes', 'visible_meshes', 'visible_triangles'}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def _png_scanlines(data):
    # Strictly validate the actual Godot/Chromium evidence format: 8-bit
    # RGB or RGBA, non-interlaced. A recomputed manifest cannot hide corruption.
    need(len(data) >= 33 and data[:8] == b'\x89PNG\r\n\x1a\n' and data[8:16] == b'\x00\x00\x00\rIHDR', 'invalid PNG header')
    width, height, depth, color, compression, filtering, interlace = struct.unpack('>IIBBBBB', data[16:29])
    need(0 < width <= 4096 and 0 < height <= 4096 and depth == 8 and color in (2, 6) and (compression, filtering, interlace) == (0, 0, 0), 'unsupported PNG evidence format')
    pos, chunks, ended, idat_closed = 8, [], False, False
    while pos + 12 <= len(data):
        length = struct.unpack('>I', data[pos:pos+4])[0]
        kind = data[pos+4:pos+8]
        stop = pos + 12 + length
        need(stop <= len(data), 'truncated PNG chunk')
        payload = data[pos+8:stop-4]
        crc = struct.unpack('>I', data[stop-4:stop])[0]
        need(zlib.crc32(kind + payload) & 0xffffffff == crc, 'PNG CRC mismatch')
        if kind == b'IHDR':
            need(pos == 8 and length == 13, 'duplicate or invalid PNG IHDR')
        elif kind == b'IDAT':
            need(not idat_closed, 'nonconsecutive PNG IDAT')
            chunks.append(payload)
        elif kind == b'IEND':
            need(length == 0 and stop == len(data), 'invalid PNG IEND or trailing data')
            ended = True
            break
        elif chunks:
            idat_closed = True
        pos = stop
    need(ended and chunks, 'missing PNG IDAT or IEND')
    stride = 1 + width * (4 if color == 6 else 3)
    expected = height * stride
    decoder = zlib.decompressobj()
    try:
        raw = decoder.decompress(b''.join(chunks), expected + 1)
    except zlib.error as error:
        raise ValueError('invalid PNG compressed data') from error
    need(len(raw) == expected and decoder.eof and not decoder.unconsumed_tail and not decoder.unused_data, 'invalid PNG scanline length or stream')
    need(all(raw[y * stride] <= 4 for y in range(height)), 'invalid PNG scanline filter')
    return width, height, (4 if color == 6 else 3), raw


def png_size(data):
    width, height, _, _ = _png_scanlines(data)
    return width, height


def archive(path, revision, expected_sha=None):
    path = Path(path)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'archive SHA-256 mismatch')
    with zipfile.ZipFile(path) as z:
        files = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in files, f'duplicate ZIP basename: {name}')
            files[name] = info
        expected = VIEWS[revision]
        need(set(files) == expected | {'evidence.json', *WORKLOAD}, 'missing or unexpected ZIP entries')
        def read(name):
            return z.read(files[name])
        manifest = json.loads(read('evidence.json'))
        need(isinstance(manifest, dict) and set(manifest) == expected, 'manifest view set mismatch')
        for name, declared in manifest.items():
            data = read(name)
            need(hashlib.sha256(data).hexdigest() == declared, f'PNG hash mismatch: {name}')
            need(png_size(data) == (900, 650), f'PNG dimensions changed: {name}')
        states = {}
        for file, lods in zip(WORKLOAD, ((8, 13), (6,))):
            rows = json.loads(read(file))
            keys = {(f, lod, d) for f in range(-1, 8) for lod in lods for d in range(5)}
            need(isinstance(rows, list) and len(rows) == len(keys), f'wrong row count: {file}')
            seen = set()
            for row in rows:
                need(isinstance(row, dict) and set(row) == FIELDS and all(type(v) is int for v in row.values()), f'invalid state fields: {file}')
                key = (row['faction'], row['lod'], row['damage'])
                need(key in keys and key not in seen, f'duplicate/invalid state: {key}')
                need(0 < row['visible_meshes'] <= row['allocated_meshes'] and row['visible_triangles'] > 0, f'invalid resource count: {key}')
                states[key] = (row['allocated_meshes'], row['visible_meshes'], row['visible_triangles'])
                seen.add(key)
            need(seen == keys, f'missing states: {file}')
        for f in range(-1, 8):
            for d in range(5):
                low, mid, high = [states[f, lod, d] for lod in (6, 8, 13)]
                need(all(a <= b for a, b in zip(low, mid)) and all(a <= b for a, b in zip(mid, high)), f'LOD resource order invalid: {(f, d)}')
            need(states[f, 6, 0][2] < states[f, 8, 0][2] < states[f, 13, 0][2], f'LOD D0 reduction absent: {f}')
    return {'revision': revision, 'sha256': digest, 'manifest': manifest, 'states': states}


def inspection_mesh_offset(revision, lod, damage):
    # V1.18 replaces six inspection smoke meshes with two continuous meshes.
    if revision in ('1.18', '1.19', '1.20', '1.21') and lod == 13:
        return -4, -4 if damage >= 2 else 0
    return 0, 0


def compare(old, new):
    need(old['states'].keys() == new['states'].keys(), 'state set changed')
    # Revision-specific inspection-only geometry; tactical states never change.
    delta = LOD13_TRIANGLE_OFFSETS.get(new['revision'], 0) - LOD13_TRIANGLE_OFFSETS.get(old['revision'], 0)
    def expected(k):
        a, m, t = old['states'][k]
        old_a, old_m = inspection_mesh_offset(old['revision'], k[1], k[2])
        new_a, new_m = inspection_mesh_offset(new['revision'], k[1], k[2])
        return a + new_a - old_a, m + new_m - old_m, t + (delta if k[1] == 13 else 0)
    changes = [k for k in old['states'] if expected(k) != new['states'][k]]
    need(not changes, f'resource regression: {changes[:5]}')
    a, b = old['manifest'], new['manifest']
    need(set(a) <= set(b), 'historical views removed')
    return {'before': old['revision'], 'after': new['revision'], 'before_sha256': old['sha256'], 'after_sha256': new['sha256'], 'matched_views': len(a), 'identical_pngs': sum(a[n] == b[n] for n in a), 'added_views': sorted(set(b) - set(a)), 'equal_resource_states': sum(old['states'][k] == new['states'][k] for k in old['states']), 'validated_resource_states': len(old['states']), 'inspection_triangle_delta': delta, 'peak_triangles': {str(lod): max(v[2] for k, v in new['states'].items() if k[1] == lod) for lod in (6, 8, 13)}}


def check_webgl_frame(frame, width, height):
    """Recheck browser-reported viewport and camera fit independently."""
    need(isinstance(frame, dict), 'invalid WebGL framing record')
    vw, vh = frame.get('viewport_width'), frame.get('viewport_height')
    need(type(vw) is int and type(vh) is int and 0 < vw <= width and 0 < vh <= height,
         'invalid WebGL framing viewport')
    values = [frame.get(k) for k in ('width_ratio', 'height_ratio', 'center_x_ratio', 'center_y_ratio')]
    need(all(type(v) is int or (type(v) is float and math.isfinite(v)) for v in values), 'nonfinite WebGL framing')
    w, h, x, y = values
    zoom = frame.get('zoom')
    need(type(zoom) in (int, float) and zoom == 1 and frame.get('underwater') is False,
         'invalid WebGL framing camera')
    need(0 < w <= 0.88 and 0 < h <= 0.82 and max(w, h) >= 0.69 and abs(x) <= 0.035 and abs(y) <= 0.035,
         'unsafe or undersized WebGL framing')


def check_compact_panel(panel):
    """Require two fully usable quick actions in the original scroll panel."""
    need(isinstance(panel, dict), 'invalid compact panel record')
    need(panel.get('state_row') is True and panel.get('same_height') is True,
         'compact panel state row mismatch')
    need(type(panel.get('quick_actions')) is int and panel['quick_actions'] == 2,
         'compact panel missing quick actions')
    ratio = panel.get('min_visible_ratio')
    height = panel.get('min_touch_height')
    need(all(type(v) is int or (type(v) is float and math.isfinite(v)) for v in (ratio, height)),
         'nonfinite compact panel bounds')
    need(0.97 <= ratio <= 1.00001 and 44 <= height <= 720,
         'compact panel clipped or undersized')


def browser(path, revision, expected_sha=None, *, expected_identity=None, require_public=False, require_framing=False):
    need(not require_public or expected_identity is not None, 'public WebGL requires expected identity')
    identity_fields = ('source_commit', 'bundle_sha256', 'patrol', 'patrol_source_sha256', 'patrol_entry', 'patrol_status')
    if expected_identity is not None:
        expected_identity = {k: expected_identity[k] for k in identity_fields}
        need(expected_identity['patrol'] == 'V' + revision and expected_identity['patrol_entry'] == '?unidad=patrol' and expected_identity['patrol_status'] == 'EN REVISION', 'invalid expected WebGL identity')
        for key, length in (('source_commit', 40), ('bundle_sha256', 64), ('patrol_source_sha256', 64)):
            value = expected_identity[key]
            need(isinstance(value, str) and len(value) == length and all(c in '0123456789abcdef' for c in value), 'invalid expected WebGL source hash')
    digest = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'WebGL archive SHA-256 mismatch')
    stages = (0, 3) if revision in ('1.9', '1.10', '1.11', '1.12', '1.13', '1.14', '1.15', '1.16', '1.17', '1.18', '1.19', '1.20', '1.21') else (0,)
    sizes = {(1280, 720), (844, 390)}
    controls = ('controls_visible', 'controls_in_quick_panel', 'water_visible', 'generic_animation_hidden', 'generic_faction_hidden')
    framing_verified = 0
    compact_panels_verified = 0
    def report_name(stage):
        return 'report.json' if stage == 0 else 'damage-report.json'
    def image_name(width, stage):
        return f'patrol-{width}.png' if stage == 0 else f'patrol-{width}-D3.png'
    with zipfile.ZipFile(path) as z:
        entries = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in entries, f'duplicate WebGL basename: {name}')
            entries[name] = info
        expected = {report_name(stage) for stage in stages} | {image_name(w, stage) for stage in stages for w, _ in sizes}
        need(set(entries) == expected, 'missing or unexpected WebGL entries')
        hashes = {}
        for stage in stages:
            rows = json.loads(z.read(entries[report_name(stage)]))
            need(isinstance(rows, list) and len(rows) == len(sizes), 'wrong WebGL viewport count')
            seen = set()
            for row in rows:
                size = (row['width'], row['height'])
                need(size in sizes and size not in seen, 'invalid or duplicate WebGL viewport')
                seen.add(size)
                info = row['info']
                need(row['errors'] == [], 'WebGL browser errors')
                need(info['role'] == 'patrol' and info['revision'] == revision and info['lod'] == 13 and info['stage'] == stage, 'incorrect WebGL model/state')
                need(info['factions'] == 9 and info['damage_states'] == 5 and all(info[key] is True for key in controls), 'invalid WebGL controls')
                if revision in ('1.9', '1.10', '1.11', '1.12', '1.13', '1.14', '1.15', '1.16', '1.17', '1.18', '1.19', '1.20', '1.21'):
                    count = 6 if stage == 3 else 0
                    need(info['visible_smoke'] == (2 if revision in ('1.18', '1.19', '1.20', '1.21') and stage == 3 else count) and info['visible_fire'] == count and info['unexpected_alpha'] == 0, 'invalid WebGL damage effects')
                if revision in ('1.20', '1.21'):
                    need(type(info.get('soft_smoke')) is int and info['soft_smoke'] == 2 and type(info.get('visible_soft_smoke')) is int and info['visible_soft_smoke'] == (2 if stage == 3 else 0), 'invalid intentional smoke shader inventory')
                if require_framing or 'framing' in info:
                    check_webgl_frame(info.get('framing'), *size)
                    framing_verified += 1
                if revision in ('1.19', '1.20', '1.21') or 'compact_panel' in info:
                    check_compact_panel(info.get('compact_panel'))
                    compact_panels_verified += 1
                data = z.read(entries[image_name(size[0], stage)])
                need(png_size(data) == size, 'WebGL screenshot dimensions changed')
                if expected_identity is not None:
                    need(row.get('identity') == expected_identity, 'WebGL identity mismatch')
                    digest_png = hashlib.sha256(data).hexdigest()
                    need(row.get('png_sha256') == digest_png, 'WebGL screenshot hash mismatch')
                    hashes[(size, stage)] = digest_png
                    entry = urlsplit(row.get('entry_url', ''))
                    params = parse_qs(entry.query)
                    alias = 'patrol' if stage == 3 or size[0] == 1280 else 'm01'
                    need(params.get('unidad') == [alias] and params.get('rev') == [expected_identity['source_commit']] and params.get('dano', ['0']) == [str(stage)], 'WebGL entry URL mismatch')
                    if require_public:
                        need(entry.scheme == 'https' and entry.netloc == 'edwinrodri12.github.io' and entry.path == '/Tarvoka/', 'WebGL evidence not from public studio')
        if expected_identity is not None and 3 in stages:
            need(all(hashes[(size, 0)] != hashes[(size, 3)] for size in sizes), 'WebGL D0/D3 screenshots identical')
    result = {'sha256': digest, 'revision': revision, 'stages': list(stages), 'screenshots': len(stages) * len(sizes), 'errors': 0}
    result['framing_verified'] = framing_verified
    result['compact_panels_verified'] = compact_panels_verified
    if expected_identity is not None:
        result['identity'] = expected_identity
        result['public_origin_required'] = require_public
    return result


def _smoke_rgb_samples(data, step=3):
    width, height, channels, raw = _png_scanlines(data)
    need((width, height) == (900, 650), 'smoke proof dimensions changed')
    row_bytes = width * channels
    previous = bytearray(row_bytes)
    pixels = []
    for y in range(height):
        start = y * (row_bytes + 1)
        filter_type = raw[start]
        row = bytearray(raw[start + 1:start + 1 + row_bytes])
        if filter_type:
            for i in range(row_bytes):
                left = row[i - channels] if i >= channels else 0
                above = previous[i]
                corner = previous[i - channels] if i >= channels else 0
                if filter_type == 1:
                    predictor = left
                elif filter_type == 2:
                    predictor = above
                elif filter_type == 3:
                    predictor = (left + above) // 2
                else:
                    p = left + above - corner
                    pa, pb, pc = abs(p - left), abs(p - above), abs(p - corner)
                    predictor = left if pa <= pb and pa <= pc else above if pb <= pc else corner
                row[i] = (row[i] + predictor) & 255
        if y % step == 0:
            pixels.extend(tuple(row[x * channels:x * channels + 3]) for x in range(0, width, step))
        previous = row
    return pixels


def smoke_proof(path, revision, expected_sha=None, *, expected_source=None):
    """Independently remeasure the actual four native smoke framebuffers."""
    digest = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'smoke proof archive SHA-256 mismatch')
    names = ('phase0.png', 'phase025.png', 'hidden.png', 'opaque.png')
    with zipfile.ZipFile(path) as z:
        entries = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in entries, 'duplicate smoke proof basename')
            entries[name] = info
        need(set(entries) == set(names) | {'smoke-proof.json'}, 'missing or unexpected smoke proof entries')
        report = json.loads(z.read(entries['smoke-proof.json']))
        need(isinstance(report, dict) and set(report) == {'schema','source_commit','revision','size','stride','hashes','counts'}, 'invalid smoke proof report')
        need(type(report['schema']) is int and report['schema'] == 1 and report['revision'] == revision and report['size'] == [900,650] and type(report['stride']) is int and report['stride'] == 3, 'invalid smoke proof schema')
        source = report['source_commit']
        need(isinstance(source,str) and (source == '' or (len(source) == 40 and all(c in '0123456789abcdef' for c in source))), 'invalid smoke proof source')
        need(expected_source is None or source == expected_source, 'smoke proof source mismatch')
        manifest = report['hashes']
        need(isinstance(manifest,dict) and set(manifest) == set(names), 'smoke proof manifest mismatch')
        samples = []
        for name in names:
            data = z.read(entries[name])
            need(hashlib.sha256(data).hexdigest() == manifest[name], 'smoke proof PNG hash mismatch: '+name)
            samples.append(_smoke_rgb_samples(data))
    counts = {'animated':0,'affected':0,'partial':0}
    animated_in_smoke = 0
    for soft, moved, bg, opaque in zip(*samples):
        animated = sum(abs(a-b) for a,b in zip(soft,moved)) > 0.025*255
        if animated:
            counts['animated'] += 1
        blended = tuple(a-b for a,b in zip(soft,bg))
        if sum(map(abs,blended)) > 0.06*255:
            counts['affected'] += 1
        full = tuple(a-b for a,b in zip(opaque,bg))
        full2 = sum(v*v for v in full)
        blend2 = sum(v*v for v in blended)
        # The forced-opaque reference identifies the actual projected smoke
        # footprint; unrelated animated pixels elsewhere cannot prove smoke motion.
        if animated and full2 > (0.08*255)**2:
            animated_in_smoke += 1
        if full2 > (0.08*255)**2 and blend2 > (0.02*255)**2 and 10000*blend2 < 7225*full2 and sum(a*b for a,b in zip(blended,full)) > 0:
            counts['partial'] += 1
    need(counts['animated'] > 20 and counts['affected'] > 30 and counts['partial'] > 30, 'smoke proof lacks real pixel changes or partial blending')
    need(animated_in_smoke > 20, 'smoke proof animation outside smoke footprint')
    declared = report['counts']
    need(isinstance(declared,dict) and set(declared) == set(counts) and all(type(v) is int and 0 <= v <= len(samples[0]) for v in declared.values()), 'invalid smoke proof counts')
    # Native Color arithmetic uses float32; permit a tiny boundary rounding
    # tolerance only for pixels lying exactly on the blend ratio threshold.
    need(all(abs(declared[k]-v) <= (2 if k == 'partial' else 0) for k,v in counts.items()), 'smoke proof pixel counts mismatch')
    return {'sha256':digest,'revision':revision,'source_commit':source,'screenshots':4,'sampled_pixels':len(samples[0]),'counts':counts,'animated_in_smoke':animated_in_smoke}


def studio(path, revision, expected_sha=None):
    digest = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'Studio archive SHA-256 mismatch')
    prefix = 'patrol_v' + revision.replace('.', '')
    expected = {prefix + f'_D{stage}.png' for stage in (0, 3)}
    with zipfile.ZipFile(path) as z:
        entries = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in entries, f'duplicate Studio basename: {name}')
            entries[name] = info
        need(set(entries) == expected, 'missing or unexpected Studio captures')
        captures = [z.read(entries[name]) for name in sorted(expected)]
        need(all(png_size(data) == (838, 648) for data in captures), 'Studio screenshot dimensions changed')
        need(captures[0] != captures[1], 'Studio D0 and D3 captures identical')
    return {'sha256': digest, 'revision': revision, 'stages': [0, 3], 'screenshots': 2}


def live(path, expected_sha=None, require_ambient=False):
    """Verify actual battle framebuffers; optionally require idle FX evidence."""
    digest = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'live archive SHA-256 mismatch')
    expected = {x + '.png' for x in ('move', 'attack_impact', 'slow_impact', 'sink_start', 'sink_mid', 'sink_end', 'counter_sink')}
    with zipfile.ZipFile(path) as z:
        entries = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in entries, f'duplicate live basename: {name}')
            entries[name] = info
        ambient = {'ambient_a.png', 'ambient_b.png'}
        actual = set(entries) - {'evidence.json'}
        has_ambient = actual == expected | ambient
        need(actual == expected or has_ambient, 'missing or unexpected live entries')
        need(not require_ambient or has_ambient, 'missing required ambient evidence')
        need('evidence.json' in entries, 'missing live manifest')
        if has_ambient:
            expected |= ambient
        manifest = json.loads(z.read(entries['evidence.json']))
        need(isinstance(manifest, dict) and set(manifest) == expected, 'live manifest view set mismatch')
        for name, declared in manifest.items():
            data = z.read(entries[name])
            need(hashlib.sha256(data).hexdigest() == declared, f'live PNG hash mismatch: {name}')
            need(png_size(data) == (900, 650), f'live PNG dimensions changed: {name}')
        need(len({manifest[f'sink_{stage}.png'] for stage in ('start', 'mid', 'end')}) == 3, 'live sinking phases identical')
        if has_ambient:
            need(manifest['ambient_a.png'] != manifest['ambient_b.png'], 'live ambient phases identical')
    return {'sha256': digest, 'screenshots': len(expected), 'distinct_sinking_phases': 3, 'distinct_ambient_phases': 2 if has_ambient else 0}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('--before-revision', choices=VIEWS, required=True)
    parser.add_argument('--after-revision', choices=VIEWS, required=True)
    parser.add_argument('--before-sha256')
    parser.add_argument('--after-sha256')
    parser.add_argument('--webgl', type=Path)
    parser.add_argument('--webgl-sha256')
    parser.add_argument('--webgl-identity', type=Path, help='Exact studio-version.json from the replay artifact')
    parser.add_argument('--require-public-webgl', action='store_true')
    parser.add_argument('--require-webgl-framing', action='store_true', help='Require valid real camera framing in every WebGL record')
    parser.add_argument('--studio', type=Path)
    parser.add_argument('--studio-sha256')
    parser.add_argument('--live', type=Path)
    parser.add_argument('--live-sha256')
    parser.add_argument('--require-live-ambient', action='store_true')
    parser.add_argument('--smoke-proof', type=Path)
    parser.add_argument('--smoke-proof-sha256')
    parser.add_argument('--smoke-proof-source')
    args = parser.parse_args(argv)
    if (args.webgl_sha256 or args.webgl_identity or args.require_public_webgl or args.require_webgl_framing) and not args.webgl:
        parser.error('WebGL options need --webgl')
    if args.require_public_webgl and not args.webgl_identity:
        parser.error('--require-public-webgl needs --webgl-identity')
    if args.studio_sha256 and not args.studio:
        parser.error('--studio-sha256 needs --studio')
    if (args.live_sha256 or args.require_live_ambient) and not args.live:
        parser.error('--live-sha256/--require-live-ambient needs --live')
    if (args.smoke_proof_sha256 or args.smoke_proof_source) and not args.smoke_proof:
        parser.error('Smoke proof options need --smoke-proof')
    try:
        old = archive(args.before, args.before_revision, args.before_sha256)
        new = archive(args.after, args.after_revision, args.after_sha256)
        result = compare(old, new)
        if args.webgl:
            identity = json.loads(args.webgl_identity.read_text(encoding='utf-8')) if args.webgl_identity else None
            result['webgl'] = browser(args.webgl, args.after_revision, args.webgl_sha256,
                                      expected_identity=identity, require_public=args.require_public_webgl,
                                      require_framing=args.require_webgl_framing)
        if args.studio:
            result['studio'] = studio(args.studio, args.after_revision, args.studio_sha256)
        if args.live:
            result['live'] = live(args.live, args.live_sha256, args.require_live_ambient)
        if args.smoke_proof:
            result['smoke_proof'] = smoke_proof(args.smoke_proof,args.after_revision,args.smoke_proof_sha256,expected_source=args.smoke_proof_source)
        print(json.dumps(result, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, TypeError, KeyError, AttributeError, zipfile.BadZipFile) as error:
        print(f'FAIL: {error}')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
