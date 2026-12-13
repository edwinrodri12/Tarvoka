"""Independent cross-archive review of an A08 hero-only repair; never release approval."""
import argparse
import hashlib
import io
import json
import re
from pathlib import Path
import zipfile

from PIL import Image, ImageChops

ANGLES = ('front', 'rear', 'left', 'right', 'top', 'bottom', 'three_quarter')
KEYS = {(lod, faction) for lod in (6, 8, 13) for faction in range(-1, 8)}
BASE_COMMIT = '2771ec75a283ee002d4f99f1f411ab937223cac8'
BASE_SHA256 = '97debb4d81cb9e0b47e4e5bd9e3309b1a2ea2a5e5a66106fb6c603391f5ee7cc'


def require(condition, message):
    if not condition:
        raise ValueError(message)


def archive(path, expected_sha, source):
    require(re.fullmatch(r'[0-9a-f]{64}', expected_sha) is not None, 'invalid expected archive SHA256')
    require(re.fullmatch(r'[0-9a-f]{40}', source) is not None, 'invalid expected source commit')
    actual = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    require(actual == expected_sha, 'archive SHA256 mismatch')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        matches = [n for n in names if n.endswith('a08-production/receipt.json')]
        require(len(matches) == 1, 'missing or ambiguous production receipt')
        prefix = matches[0].removesuffix('receipt.json')
        receipt = json.loads(z.read(matches[0]))
        require(receipt['source_commit'] == source and type(receipt['failures']) is int and receipt['failures'] == 0, 'receipt source or failure count')
        require(all(type(v['lod']) is int and type(v['faction']) is int and
                    isinstance(v['reference'], str) and re.fullmatch(r'[0-9a-f]{64}', v['reference'])
                    for v in receipt['variants']), 'invalid variant key or geometry digest')
        rows = {(v['lod'], v['faction']): v for v in receipt['variants']}
        require(len(receipt['variants']) == 27 and set(rows) == KEYS, 'variant inventory')
        require(receipt['final'] == receipt['approved'], 'within-run camera/metric mismatch')
        images = {}
        for tag in ('final', 'approved', 'bastion'):
            views = receipt[tag]['frames']
            require(set(views) == set(ANGLES), 'angle inventory')
            for angle in ANGLES:
                n = prefix + tag + '_' + angle + '.png'
                require(names.count(n) == 1, 'missing or duplicate PNG: ' + n)
                with Image.open(io.BytesIO(z.read(n))) as img:
                    require(img.format == 'PNG' and img.size == (966, 720), 'unexpected raster format/size')
                    require(img.size == (views[angle]['width'], views[angle]['height']), 'raster/receipt size mismatch')
                    require(img.mode == 'RGBA', 'unexpected native PNG channel format')
                    rgba = img.convert('RGBA')
                    require(rgba.getcolors(32) is None, 'blank or low-detail raster')
                    images[tag, angle] = rgba
    return receipt, rows, images


def difference(a, b):
    require(a.size == b.size, 'different image dimensions')
    bands = ImageChops.difference(a, b).split()
    rgb = ImageChops.lighter(ImageChops.lighter(bands[0], bands[1]), bands[2])
    mask = ImageChops.lighter(rgb, bands[3])
    return {'pixels': a.width * a.height - mask.histogram()[0],
            'alpha_pixels': a.width * a.height - bands[3].histogram()[0],
            'bbox': mask.getbbox(), 'max_rgba_delta': [band.getextrema()[1] for band in bands]}


def compare(baseline, candidate, *, report_only=False):
    br, bv, bi = baseline
    cr, cv, ci = candidate
    require(br['source_commit'] != cr['source_commit'], 'candidate must be a different commit')
    require(br['final'] == cr['final'] and br['bastion'] == cr['bastion'], 'camera, framing or visual inventory changed')
    for key in sorted(KEYS):
        require(bv[key]['production'] == cv[key]['production'], 'production evidence changed: ' + str(key))
        if key[0] < 13:
            require(bv[key] == cv[key], 'tactical variant changed: ' + str(key))
    changed_hero = [key[1] for key in sorted(KEYS) if key[0] == 13 and bv[key]['reference'] != cv[key]['reference']]
    require(len(changed_hero) == 9, 'expected geometry change in all nine hero variants')
    report = {'baseline': br['source_commit'], 'candidate': cr['source_commit'],
              'tactical_variants_exact': 18, 'hero_variants_changed': changed_hero,
              'strict_candidate': {}, 'cross_version_approved': {}, 'bastion_control': {},
              'release_approved': False}
    for angle in ANGLES:
        report['strict_candidate'][angle] = difference(ci['final', angle], ci['approved', angle])
        report['cross_version_approved'][angle] = difference(bi['approved', angle], ci['final', angle])
        report['bastion_control'][angle] = difference(bi['bastion', angle], ci['bastion', angle])
    checks = {
        'strict_rgba': all(v['pixels'] == 0 for v in report['strict_candidate'].values()),
        'bastion_exact': all(v['pixels'] == 0 for v in report['bastion_control'].values()),
        'approved_alpha_exact': all(v['alpha_pixels'] == 0 for v in report['cross_version_approved'].values()),
    }
    report['checks'] = checks
    report['contract_passed'] = all(checks.values())
    report['requires_visual_review'] = True
    if not report_only:
        require(checks['strict_rgba'], 'candidate strict RGBA mismatch')
        require(checks['bastion_exact'], 'Bastion control changed')
        require(checks['approved_alpha_exact'], 'alpha changed versus approved baseline')
    return report


def evidence_identity(archive_sha, bundle):
    receipt, _, images = bundle
    return {'archive_sha256': archive_sha, 'source_commit': receipt['source_commit'],
            'rgba_sha256': {tag: {angle: hashlib.sha256(images[tag, angle].tobytes()).hexdigest()
                                  for angle in ANGLES} for tag in ('final', 'approved', 'bastion')}}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline', type=Path)
    p.add_argument('candidate', type=Path)
    p.add_argument('--candidate-sha256', required=True)
    p.add_argument('--candidate-commit', required=True)
    p.add_argument('--output', required=True, type=Path)
    a = p.parse_args()
    baseline = archive(a.baseline, BASE_SHA256, BASE_COMMIT)
    candidate = archive(a.candidate, a.candidate_sha256, a.candidate_commit)
    report = compare(baseline, candidate, report_only=True)
    report['evidence'] = {'baseline': evidence_identity(BASE_SHA256, baseline),
                          'candidate': evidence_identity(a.candidate_sha256, candidate)}
    a.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    if not report['contract_passed']:
        p.exit(1, 'FAIL A08 cross-archive raster contract; full seven-angle report saved\n')
    print('PASS A08 cross-archive contract; inspect cross-version deltas; NOT release approval')


if __name__ == '__main__':
    main()
