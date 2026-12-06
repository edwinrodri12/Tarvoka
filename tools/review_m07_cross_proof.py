"""Check that M07 native and shared WebGL evidence describe the same candidate.

Diagnostic mode is for incomplete historical runs only, never approval.
Separate native PNG decoding and successful CI are still required.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from zipfile import ZipFile
from urllib.parse import parse_qs, urlsplit

from review_m01_evidence import _png_scanlines, png_size


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def opaque_rgb_sha(frame):
    """Hash reconstructed RGB, independent of compression and PNG filters.

    Use the existing strict decoder for format, CRC and stream validation.
    Browser captures are opaque; RGB and fully opaque RGBA are equivalent.
    No dependency on Pillow or on the native 900x650 smoke viewport.
    """
    width, height, channels, raw = _png_scanlines(frame)
    row_bytes = width * channels
    stride = row_bytes + 1
    previous = bytearray(row_bytes)
    digest = hashlib.sha256()
    uniform_row = None
    varied = False
    for y in range(height):
        start = y * stride
        filter_type = raw[start]
        row = bytearray(raw[start + 1:start + stride])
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
        if channels == 4:
            need(all(v == 255 for v in row[3::4]), 'browser framebuffer is not opaque')
            rgb = bytearray(width * 3)
            rgb[0::3], rgb[1::3], rgb[2::3] = row[0::4], row[1::4], row[2::4]
        else:
            rgb = row
        if uniform_row is None:
            uniform_row = rgb[:3] * width
        if not varied and rgb != uniform_row:
            varied = True
        digest.update(rgb)
        previous = row
    need(varied, 'uniform browser framebuffer')
    return digest.hexdigest()


def rgb_receipt_coverage(report, label, required=False):
    """Historical reports have no RGB receipt; new reports must be complete."""
    declared = sum('rgb_sha256' in row for row in report)
    need(declared == len(report) or (declared == 0 and not required),
         label + ' decoded RGB receipt coverage incomplete')
    return declared == len(report)


def read_json(archive, name):
    return json.loads(archive.read(name))


def check_browser_contract(row, case, candidate):
    """Independently replay the browser's framing and control assertions."""
    width, height, stage = case
    info = row['info']
    integers = {'factions': 9, 'damage_states': 5, 'lod_states': 3,
                'unexpected_alpha': 0}
    need(all(type(info.get(k)) is int and info[k] == v for k, v in integers.items()),
         'browser selector inventory or alpha mismatch')
    need(all(info.get(k) is True for k in ('controls_visible', 'controls_in_quick_panel',
         'generic_animation_hidden', 'generic_faction_hidden', 'water_visible')),
         'browser controls not mounted in shared studio')
    need(info.get('visible_smoke') is (stage == 3) and info.get('visible_fire') is (stage == 3),
         'browser damage effect mismatch')
    panel = info.get('compact_panel')
    need(isinstance(panel, dict) and panel.get('state_row') is True and
         type(panel.get('quick_actions')) is int and panel['quick_actions'] == 2,
         'browser compact panel mismatch')
    def finite(value):
        return type(value) in (int, float) and math.isfinite(value)
    touch, visible = panel.get('min_touch_height'), panel.get('min_visible_ratio')
    need(finite(touch) and touch >= 44 and finite(visible) and 0.97 <= visible <= 1,
         'browser touch target or visibility mismatch')
    vw, vh = info.get('viewport_width'), info.get('viewport_height')
    need(type(vw) is int and type(vh) is int and 0 < vw <= width and 0 < vh <= height and
         type(info.get('frame_points')) is int and info['frame_points'] > 0,
         'browser viewport or frame points mismatch')
    w, h, x, y = (info.get(k) for k in ('width_ratio', 'height_ratio', 'center_x', 'center_y'))
    need(all(finite(v) for v in (w, h, x, y)) and 0 < w <= 0.98 and 0 < h <= 0.98 and
         max(w, h) >= 0.4 and 0 <= x-w/2 <= x+w/2 <= 1 and 0 <= y-h/2 <= y+h/2 <= 1,
         'browser framing clipped or undersized')
    url = urlsplit(row.get('url', ''))
    query = parse_qs(url.query, keep_blank_values=True)
    alias = 'm07' if width == 1280 else 'landing_ship'
    need(url.scheme in ('http', 'https') and bool(url.netloc) and
         query == {'unidad': [alias], 'rev': [candidate], 'dano': [str(stage)]},
         'browser entry URL mismatch')


def check_manual_selection(row, required=False):
    """Validate the archived input round-trip, not just the final model pose."""
    record = row.get('manual_selection')
    if row['stage'] != 0:
        need(record is None, 'manual selection on nonhealthy case')
        return False
    if record is None:
        need(not required, 'missing manual selector proof')
        return False
    need(isinstance(record, dict) and record.get('passed') is True and
         record.get('route') == ['m07_landing', 'apc', 'm07_landing'] and
         record.get('input') == 'canvas mouse click, arrow keys, Enter',
         'invalid manual selector route or input')
    ids = [record.get(k) for k in ('viewport_id', 'initial_model',
                                  'bastion_model', 'returned_model')]
    need(all(isinstance(v, str) and re.fullmatch(r'[1-9][0-9]*', v) for v in ids) and
         len(set(ids)) == 4, 'invalid or reused manual selector instance identity')
    targets = []
    for key in ('bastion_focus', 'm07_focus'):
        focus = record.get(key)
        need(isinstance(focus, list) and len(focus) > 0 and
             all(type(v) is int and v >= 0 for v in focus[1:]) and
             type(focus[0]) is int and focus[0] >= -1 and focus[-1] >= 0 and
             all(a != b for a, b in zip(focus, focus[1:])),
             'invalid manual selector focus path')
        targets.append(focus[-1])
    need(targets[0] != targets[1], 'manual selector targets coincide')
    return True


def audit(native_path, web_path, candidate, diagnostic=False, require_manual=False, require_rgb=False):
    need(not (diagnostic and require_manual), 'manual selector proof requires strict mode')
    need(not (diagnostic and require_rgb), 'decoded RGB proof requires strict mode')
    need(bool(re.fullmatch('[a-f0-9]{40}', candidate)), 'invalid candidate SHA')
    with ZipFile(native_path) as native, ZipFile(web_path) as web:
        for archive in (native, web):
            names = archive.namelist()
            need(len(names) == len(set(names)), 'duplicate archive member')
            need(archive.testzip() is None, 'archive CRC failure')
        manifest = read_json(web, 'studio-version.json')
        need(manifest.get('source_commit') == candidate, 'WebGL candidate mismatch')
        need(manifest.get('m07_entry') == '?unidad=m07', 'not the shared M07 entry')
        bundle = manifest.get('bundle_sha256')
        need(isinstance(bundle, str) and bool(re.fullmatch('[a-f0-9]{64}', bundle)), 'invalid WebGL bundle hash')
        revision = manifest.get('m07', '')
        need(bool(re.fullmatch(r'V\d+\.\d+', revision)), 'invalid M07 revision')
        art = sha(web.read('M07LandingShipV1.gd'))
        controls = sha(web.read('M07StudioControlsV1.gd'))
        need(art == manifest.get('m07_source_sha256') and controls == manifest.get('m07_controls_sha256'), 'WebGL source hash mismatch')
        workload = read_json(native, 'workload.json')
        need(workload.get('schema') == 1 and 'V'+workload.get('revision','') == revision, 'native revision mismatch')
        rows = workload.get('states', [])
        keys = {(f,l,d) for f in range(-1,8) for l in (6,8,13) for d in range(5)}
        index = {}
        for row in rows:
            key = (row['faction'], row['lod'], row['damage'])
            need(all(type(v) is int for v in key) and key in keys and key not in index, 'invalid native state inventory')
            need(all(type(row.get(k)) is int and row[k]>0 for k in ('allocated_meshes','allocated_triangles','visible_meshes','visible_triangles')), 'invalid native counts')
            need(row['visible_meshes'] <= row['allocated_meshes'] and row['visible_triangles'] <= row['allocated_triangles'], 'native visibility exceeds allocation')
            index[key] = row
        need(set(index) == keys, 'missing native states')
        for l in (6,8,13):
            for d in range(5):
                ref = index[-1,l,d]
                need(all(all(index[f,l,d][k] == ref[k] for k in ('allocated_meshes','allocated_triangles','visible_meshes','visible_triangles')) for f in range(8)), 'native faction parity mismatch')
        proof_present = 'native-proof.json' in native.namelist()
        need(proof_present or diagnostic, 'native approval proof absent; use diagnostic only for historical incomplete run')
        if proof_present:
            proof = read_json(native, 'native-proof.json')
            need(proof.get('schema') == 1 and proof.get('states') == len(index), 'invalid native proof schema or state count')
            need(proof.get('candidate_head') == candidate and proof.get('revision') == revision[1:], 'native proof candidate mismatch')
            need(proof.get('art_sha256') == art and proof.get('controls_sha256') == controls, 'native and WebGL sources differ')
            need(sha(native.read('M07LandingShipV1.gd')) == art and sha(native.read('M07StudioControlsV1.gd')) == controls, 'native archived source mismatch')
            need(sha(native.read('workload.json')) == proof.get('workload_sha256'), 'native workload hash mismatch')
            png_hashes = proof.get('png_sha256', {})
            need(len(png_hashes) == 16 and set(png_hashes) == {n for n in native.namelist() if n.endswith('.png')}, 'native frame inventory mismatch')
            need(all(sha(native.read(n)) == digest for n,digest in png_hashes.items()), 'native frame hash mismatch')
        report = read_json(web, 'report.json')
        need(isinstance(report, list) and len(report)==4 and all(isinstance(row, dict) for row in report), 'expected four browser cases')
        declared_rgb = rgb_receipt_coverage(report, 'browser', required=require_rgb)
        expected = {(1280,720,0),(1280,720,3),(844,390,0),(844,390,3)}
        counts = []
        frame_hashes = {}
        pixel_hashes = {}
        manual_cases = 0
        seen = set()
        for row in report:
            case = (row['width'], row['height'], row['stage'])
            need(all(type(v) is int for v in case) and case in expected and case not in seen, 'unexpected browser case')
            seen.add(case)
            need(row.get('source_commit') == candidate and row.get('art_sha256') == art and row.get('controls_sha256') == controls and row.get('bundle_sha256') == manifest.get('bundle_sha256'), 'browser case source mismatch')
            info = row['info']
            need(row.get('errors') == [] and info.get('role') == 'm07_landing' and info.get('revision') == revision[1:] and info.get('stage') == case[2] and info.get('lod') == 13 and info.get('same_selector') is True and info.get('same_viewport') is True, 'browser case is not the exact shared model')
            check_browser_contract(row, case, candidate)
            manual_cases += int(check_manual_selection(row, require_manual))
            ref = index[0,13,case[2]]
            need(info.get('triangles') == ref['visible_triangles'] and info.get('visible_meshes') == ref['visible_meshes'], 'native/WebGL geometry parity mismatch')
            name = f'm07-{case[0]}-D{case[2]}.png'
            frame = web.read(name)
            digest = sha(frame)
            need(digest == row.get('png_sha256'), 'browser screenshot hash mismatch')
            need(png_size(frame) == case[:2], 'browser screenshot dimensions mismatch')
            frame_hashes[case] = digest
            pixel_hashes[case] = opaque_rgb_sha(frame)
            if declared_rgb:
                need(row.get('rgb_sha256') == pixel_hashes[case], 'browser decoded RGB receipt mismatch')
            counts.append({'width':case[0],'height':case[1],'damage':case[2],'triangles':info['triangles'],'meshes':info['visible_meshes'],'rgb_sha256':pixel_hashes[case]})
        need(seen == expected, 'missing browser case')
        need(manual_cases in (0, 2), 'incomplete manual selector coverage')
        for width, height in ((1280, 720), (844, 390)):
            need(frame_hashes[width,height,0] != frame_hashes[width,height,3],
                 'browser damage screenshots identical')
            need(pixel_hashes[width,height,0] != pixel_hashes[width,height,3],
                 'browser damage pixels identical after decoding')
        return {'candidate':candidate,'revision':revision,'mode':'diagnostic' if diagnostic else 'cross-proof','native_proof_present':proof_present,'native_states':len(index),'browser_cases':counts,'manual_selector_cases':manual_cases,'browser_rgb_receipts':declared_rgb,'art_sha256':art,'controls_sha256':controls}


def audit_public(native_path, web_path, public_path, candidate, require_manual=False, require_rgb=False):
    """Verify archived public replay against the exact pre-deployment bundle.

    The browser CI must still succeed; this does not contact the live site.
    Animated damage captures may differ between runs, unlike identity/counts.
    """
    result = audit(native_path, web_path, candidate, require_manual=require_manual, require_rgb=require_rgb)
    with ZipFile(web_path) as web, ZipFile(public_path) as public:
        manifest = read_json(web, 'studio-version.json')
        expected = {(r['width'], r['height'], r['stage']): r for r in read_json(web, 'report.json')}
        names = public.namelist()
        expected_names = {'report.json'} | {f'm07-{w}-D{d}.png' for w, h, d in expected}
        need(len(names) == len(set(names)) and set(names) == expected_names,
             'invalid public archive inventory')
        need(public.testzip() is None, 'public archive CRC failure')
        report = read_json(public, 'report.json')
        need(isinstance(report, list) and len(report) == len(expected) and all(isinstance(row, dict) for row in report), 'wrong public browser case count')
        declared_rgb = rgb_receipt_coverage(report, 'public', required=result['browser_rgb_receipts'])
        seen, hashes, pixels, cases = set(), {}, {}, []
        public_manual_cases = 0
        for row in report:
            case = (row['width'], row['height'], row['stage'])
            need(all(type(v) is int for v in case) and case in expected and case not in seen,
                 'unexpected public browser case')
            seen.add(case)
            url = urlsplit(row.get('url', ''))
            need((url.scheme, url.netloc, url.path, url.fragment) ==
                 ('https', 'edwinrodri12.github.io', '/Tarvoka/', ''), 'not the official public studio URL')
            previous = expected[case]
            need(all(row.get(k) == previous[k] for k in ('source_commit', 'bundle_sha256',
                 'art_sha256', 'controls_sha256')), 'public replay identity mismatch')
            need(row.get('errors') == [], 'public replay browser errors')
            check_browser_contract(row, case, candidate)
            manual = check_manual_selection(row, require_manual or previous.get('manual_selection') is not None)
            need(manual == (previous.get('manual_selection') is not None), 'public manual selector coverage differs')
            public_manual_cases += int(manual)
            info = row['info']
            stable = ('role', 'revision', 'stage', 'lod', 'same_selector', 'same_viewport',
                      'triangles', 'visible_meshes')
            need(all(type(info.get(k)) is type(previous['info'][k]) and
                     info[k] == previous['info'][k] for k in stable), 'public replay model parity mismatch')
            w, h, d = case
            frame = public.read(f'm07-{w}-D{d}.png')
            digest = sha(frame)
            need(digest == row.get('png_sha256'), 'public screenshot hash mismatch')
            need(png_size(frame) == (w, h), 'public screenshot dimensions mismatch')
            hashes[case] = digest
            pixels[case] = opaque_rgb_sha(frame)
            if declared_rgb:
                need(row.get('rgb_sha256') == pixels[case], 'public decoded RGB receipt mismatch')
            cases.append({'width': w, 'height': h, 'damage': d, 'url': row['url'],
                          'triangles': info['triangles'], 'meshes': info['visible_meshes'],
                          'png_sha256': digest, 'rgb_sha256': pixels[case], 'same_png_as_predeploy': digest == previous['png_sha256']})
        need(seen == set(expected), 'missing public browser case')
        for w, h in ((1280, 720), (844, 390)):
            need(hashes[w,h,0] != hashes[w,h,3], 'public damage screenshots identical')
            need(pixels[w,h,0] != pixels[w,h,3], 'public damage pixels identical after decoding')
    result.update(mode='public-cross-proof', bundle_sha256=manifest['bundle_sha256'],
                  public_archive_sha256=sha(Path(public_path).read_bytes()), public_cases=cases,
                  public_manual_selector_cases=public_manual_cases, public_rgb_receipts=declared_rgb)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('native', type=Path)
    parser.add_argument('webgl', type=Path)
    parser.add_argument('--candidate', required=True)
    parser.add_argument('--diagnostic', action='store_true')
    parser.add_argument('--public', type=Path, help='exact post-deployment public replay ZIP')
    parser.add_argument('--require-manual-selector', action='store_true',
                        help='require both healthy browser cases to include real popup round-trip proof')
    parser.add_argument('--require-rgb-receipts', action='store_true',
                        help='require all decoded RGB receipts before and after deployment')
    args = parser.parse_args()
    if (args.public or args.require_manual_selector or args.require_rgb_receipts) and args.diagnostic:
        parser.error('public, manual selector or decoded RGB proof requires strict native proof, not --diagnostic')
    if args.public:
        result = audit_public(args.native, args.webgl, args.public, args.candidate,
                              require_manual=args.require_manual_selector, require_rgb=args.require_rgb_receipts)
    else:
        result = audit(args.native, args.webgl, args.candidate, diagnostic=args.diagnostic,
                       require_manual=args.require_manual_selector, require_rgb=args.require_rgb_receipts)
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
