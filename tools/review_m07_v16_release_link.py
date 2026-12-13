"""Link already validated native, comparison, frame and unified WebGL archives.

Independent offline cross-check; does not replace their runtime gates or visual review.
Pass exact Actions archive digests and explicit checkout identities.
A merged deployment may reuse native art evidence only if source hashes match;
this does not certify unrelated changes in the merged checkout.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
from urllib.parse import parse_qs, urlsplit
from zipfile import ZipFile

from PIL import Image
from review_m07_v16_package import MAX_PACK, SOURCES, need, read_pages, sha, unique_json, verify_candidate

ART = set(SOURCES[:1] + SOURCES[3:7])
CASES = {(w, h, d) for w, h in ((1280, 720), (844, 390)) for d in (0, 3)}
PROFILE = '1.6-weather-glass'


def hashes(raw, commit, checkout):
    need(checkout.decode().strip() == commit, 'native checkout mismatch')
    result = {}
    for line in raw.decode().splitlines():
        m = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
        need(m is not None and m[2] not in result, 'invalid source receipt')
        result[m[2]] = m[1]
    need(ART <= result.keys(), 'incomplete art receipt')
    return result


def link_sources(receipts, web_sources):
    for receipt in receipts:
        need(all(receipt.get(p) == web_sources.get(p) for p in ART), 'native/WebGL art source mismatch')
    need(receipts[-1].get(SOURCES[-1]) == web_sources.get(SOURCES[-1]), 'frame helper source mismatch')


def archive(path, digest):
    p = Path(path)
    need(re.fullmatch('[a-f0-9]{64}', digest) and p.stat().st_size <= 512 * 1024 * 1024, 'invalid archive identity/size')
    with p.open('rb') as f:
        actual = hashlib.sha256()
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            actual.update(chunk)
        need(actual.hexdigest() == digest, 'archive digest mismatch')
    z = ZipFile(p)
    try:
        entries = z.infolist()
        need(len(entries) <= 20000 and len({x.filename for x in entries}) == len(entries), 'duplicate/oversized archive inventory')
        need(sum(x.file_size for x in entries) <= 1024 * 1024 * 1024, 'oversized archive payload')
        return z
    except Exception:
        z.close()
        raise


def check_browser(browser, manifest, commit, comparison):
    rows = unique_json(b'{"rows":' + browser.read('report.json') + b'}')['rows']
    need(isinstance(rows, list) and len(rows) == 4, 'browser case count')
    pixels, seen = {}, set()
    identity = {k: manifest[k] for k in ('m07_inspection_revision', 'm07_inspection_status', 'm07_inspection_sources_sha256', 'm07_inspection_profile')}
    for row in rows:
        w, h, d = case = (row['width'], row['height'], row['stage'])
        need(case in CASES and case not in seen and all(type(v) is int for v in case), 'browser case identity')
        seen.add(case)
        need(row['source_commit'] == commit and row['bundle_sha256'] == manifest['bundle_sha256'] and row['inspection'] == identity, 'browser revision/bundle/profile mismatch')
        need(row['art_sha256'] == manifest['m07_source_sha256'] and row['controls_sha256'] == manifest['m07_controls_sha256'] and row['errors'] == [], 'browser source/error mismatch')
        url = urlsplit(row['url'])
        need(parse_qs(url.query) == {'unidad': ['m07' if w == 1280 else 'landing_ship'], 'rev': [commit], 'dano': [str(d)]}, 'browser URL mismatch')
        expected = comparison['models'][f'candidate_D{d}']
        for info in (row['info'], row['direct_info']):
            need(info['inspection_finish'] == '1.6' and info['material_polish'] == PROFILE and info['stage'] == d and info['lod'] == 13, 'browser live model mismatch')
            need((info['polished_glass'], info['polished_scars'], info['polished_ladder']) == (7, 2, 6), 'browser live polish inventory mismatch')
            need(info['triangles'] == expected['triangles'] and info['visible_meshes'] == expected['visible_meshes'], 'native/browser visible geometry mismatch')
            need(info['intentional_visible_smoke_quads'] == expected['visible_sprite_quads'], 'native/browser FX mismatch')
        if d == 0:
            need(row['manual_selection']['passed'] is True, 'missing real selector roundtrip')
        raw = browser.read(f'm07-{w}-D{d}.png')
        need(sha(raw) == row['png_sha256'], 'browser PNG digest mismatch')
        with Image.open(io.BytesIO(raw)) as im:
            need(im.format == 'PNG' and im.size == (w, h), 'browser image identity')
            rgba = im.convert('RGBA')
            need(rgba.getchannel('A').getextrema() == (255, 255), 'nonopaque browser frame')
            rgb = rgba.convert('RGB')
            need(any(lo != hi for lo, hi in rgb.getextrema()), 'uniform browser frame')
            pixels[case] = sha(rgb.tobytes())
        need(pixels[case] == row['rgb_sha256'], 'browser RGB digest mismatch')
    need(seen == CASES and all(pixels[w, h, 0] != pixels[w, h, 3] for w, h in ((1280, 720), (844, 390))), 'missing or unchanged damage evidence')
    return len(seen)


def audit(commit, inputs, native_commit=None):
    from contextlib import ExitStack
    need(re.fullmatch('[a-f0-9]{40}', commit), 'invalid source commit')
    native_commit = commit if native_commit is None else native_commit
    need(re.fullmatch('[a-f0-9]{40}', native_commit), 'invalid native source commit')
    with ExitStack() as stack:
        n, c, f, b, p = [stack.enter_context(archive(*inputs[k])) for k in ('native', 'comparison', 'frame', 'browser', 'preview')]
        receipts = [hashes(z.read('source-sha256.txt'), native_commit, z.read('checkout.txt')) for z in (n, c, f)]
        manifest = unique_json(b.read('studio-version.json'))
        names = set(p.namelist())
        if 'artifact.tar' in names:
            need('index.pck' not in names, 'ambiguous package format')
            pack, packed_manifest = read_pages(*inputs['preview'])
            need(packed_manifest == manifest, 'preview/browser manifest mismatch')
            package_format = 'pages-tar'
        else:
            need(b.read('studio-version.json') == p.read('studio-version.json'), 'preview/browser manifest mismatch')
            need(p.getinfo('index.pck').file_size <= MAX_PACK, 'oversized PCK')
            pack = p.read('index.pck')
            package_format = 'preview-zip'
        need(manifest.get('m07_inspection_profile') == PROFILE, 'wrong inspection profile')
        sources = {path: sha(b.read(path)) for path in SOURCES}
        link_sources(receipts, sources)
        identity = {'m07_inspection_revision': 'V1.6', 'm07_inspection_status': 'EN REVISION', 'm07_inspection_sources_sha256': sources, 'm07_inspection_profile': PROFILE}
        receipt = verify_candidate(pack, manifest, identity, commit)
        comp = unique_json(c.read('comparison.json'))
        native = unique_json(n.read('receipt.json'))
        frame = unique_json(f.read('report.json'))
        need(native['failures'] == comp['failures'] == frame['failures'] == 0, 'reported runtime failure')
        need(len(native['states']) == 27 and len(frame['cases']) == 36, 'native/frame inventory mismatch')
        cases = check_browser(b, manifest, commit, comp)
        return {'source_commit': commit, 'native_commit': native_commit, 'package_format': package_format, 'bundle_sha256': receipt['bundle_sha256'], 'matched_art_sources': len(ART), 'compiled_resources': len(receipt['compiled']), 'browser_cases': cases, 'scope': 'offline archive linkage only; requires successful runtime gates and visual approval'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--commit', required=True, help='exact WebGL source commit')
    parser.add_argument('--native-commit', help='exact native/comparison/frame checkout if different')
    for kind in ('native', 'comparison', 'frame', 'browser', 'preview'):
        parser.add_argument('--' + kind, nargs=2, metavar=('ZIP', 'SHA256'), required=True)
    args = parser.parse_args()
    print(json.dumps(audit(args.commit, vars(args), args.native_commit), indent=2))


if __name__ == '__main__':
    main()
