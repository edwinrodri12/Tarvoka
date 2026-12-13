"""Independently audit archived M02 WebGL screenshots and native receipts."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from urllib.parse import urljoin
from pathlib import Path
from PIL import Image

CASES = [('m02', 1280, 720, False), ('lancha_misilera', 844, 390, True)]
FRAMES = ('idle', 'move', 'attack', 'impact', 'damage2', 'damage3', 'sink', 'restored')
PAIRS = [('move', 'idle', 'move'), ('attack', 'idle', 'attack'),
         ('impact', 'idle', 'impact'), ('damage3', 'damage2', 'damage3'),
         ('sink', 'damage3', 'sink'), ('restoration', 'sink', 'restored')]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def warm(rgb):
    r, g, b = rgb[:3]
    return r > 130 and r > g + 20 and g > b + 10


def frame(raw, record, size):
    require(sha(raw) == record['frame'], 'PNG digest mismatch')
    with Image.open(io.BytesIO(raw)) as image:
        require(image.format == 'PNG' and image.size == size, 'PNG format or dimensions')
        image = image.convert('RGBA')
    rect = record['crop']
    require(len(rect) == 4 and all(type(n) is int for n in rect), 'crop coordinates')
    x, y, x1, y1 = rect
    require(0 <= x <= x1 <= size[0] and 0 <= y <= y1 <= size[1]
            and x1-x >= 80 and y1-y >= 80, 'crop bounds')
    cropped = image.crop(rect)
    require(sha(cropped.tobytes()) == record['viewport'], 'viewport digest mismatch')
    colors = len({image.getpixel((i, j)) for i in range(x, x1) if i % 4 == 0
                  for j in range(y, y1) if j % 4 == 0})
    require(colors == record['colors'] and colors >= 12, 'viewport color evidence')
    require(sum(map(warm, cropped.getdata())) == record['warm'], 'warm pixel count')
    return cropped, rect


def difference(a, b):
    require(a[1] == b[1], 'viewport crop moved')
    changed = heat = 0
    for old, new in zip(a[0].getdata(), b[0].getdata()):
        if max(abs(old[i] - new[i]) for i in range(3)) >= 12:
            changed += 1
            heat += warm(new)
    return {'changed_pixels': changed, 'warm_changed_pixels': heat}


def audit(archive, expected, base):
    require(base.startswith(('https://', 'http://')) and base.endswith('/'), 'base URL')
    with zipfile.ZipFile(archive) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), 'duplicate ZIP entries')
        require(z.testzip() is None, 'ZIP CRC mismatch')
        receipt = json.loads(z.read('receipt.json'))
        m = receipt['manifest']
        for field, pattern in [('source_commit', '[a-f0-9]{40}'), ('bundle_sha256', '[a-f0-9]{64}'),
                               ('m02_source_sha256', '[a-f0-9]{64}'), ('m02_revision', r'\d+\.\d+\.\d+')]:
            require(re.fullmatch(pattern, m[field]) and m[field] == expected[field], 'identity: '+field)
        require(m['m02_entry'] == '?unidad=m02', 'wrong entry')
        reports = receipt['reports']
        require(len(reports) == len(CASES), 'report count')
        expected_png = {f'{alias}-{name}.png' for alias, *_ in CASES for name in FRAMES}
        require({n for n in names if n.lower().endswith('.png')} == expected_png, 'PNG inventory')
        checked = []
        for report, (alias, width, height, touch) in zip(reports, CASES):
            require((report['alias'], report['width'], report['height'], report['touch']) == (alias, width, height, touch), 'wrong browser case')
            require(report['catalog_link'] == urljoin(base, '?unidad=m02'), 'wrong catalog link')
            render = report['render']
            require(render['contexts'] >= 1 and render['draws'] >= 32 and render['delta'] >= 16 and render['lost'] == 0, 'WebGL render proof')
            transfer = report['transfer']
            pck = urljoin(base, 'index.pck')
            require(transfer['url'] in (pck, pck+'?rev='+m['source_commit']) and transfer['sha256'] == m['bundle_sha256'] and 0 < transfer['bytes'] <= 128*1024*1024, 'PCK receipt')
            entry = report['entry']
            require(entry['role'] == 'missile_boat' and entry['revision'] == m['m02_revision'] and entry['lod'] == 13 and entry['stage'] == 0 and entry['same_selector'] is True and entry['native_viewport'] is True, 'native entry')
            require(report['low']['lod'] == 6 and report['high']['lod'] == 13 and entry['actor'] != report['low']['actor'] != report['high']['actor'], 'LOD transition')
            settled = report['settled']
            require(report['sink']['sink_y'] < -1 and settled['stage'] == 4 and settled['sink_y'] < -2 and settled['sink_phase'] == 1 and settled['playing'] is False, 'sink receipt')
            for name in ('stopped', 'blocked', 'wreckLow', 'wreckHigh'):
                s = report[name]
                require(s['sink_phase'] == 1 and s['sink_y'] == settled['sink_y'] and s['stage'] == 4, 'wreck continuity '+name)
            require(report['stopped']['foam'] is False and report['blocked']['playing'] is False and report['blocked']['attack'] is False, 'blocked wreck actions')
            require(report['wreckLow']['lod'] == 6 and report['wreckHigh']['lod'] == 13 and settled['actor'] != report['wreckLow']['actor'] != report['wreckHigh']['actor'], 'wreck LOD transition')
            restored = report['repaired']
            require(restored['stage'] == 0 and restored['sink_y'] == 0 and restored['sink_phase'] == 0 and all(restored[k] is False for k in ('playing', 'wake', 'foam')), 'restoration receipt')
            require(set(report['frames']) == set(FRAMES) and set(report['pixelProof']) == {p[0] for p in PAIRS}, 'frame or comparison inventory')
            frames = {name: frame(z.read(f'{alias}-{name}.png'), report['frames'][name], (width, height)) for name in FRAMES}
            require(report['frames']['damage3']['warm'] > report['frames']['damage2']['warm'], 'D3 warm visibility')
            require(report['frames']['idle']['viewport'] != report['frames']['sink']['viewport'], 'sink differs from idle')
            for label, first, second in PAIRS:
                proof = difference(frames[first], frames[second])
                require(proof == report['pixelProof'][label], 'raster receipt mismatch '+label)
                require(proof['changed_pixels'] >= 35 and (label != 'damage3' or proof['warm_changed_pixels'] >= 20), 'raster threshold '+label)
            checked.append({'alias': alias, 'frames': len(frames), 'comparisons': len(PAIRS)})
    return {'identity': {k: m[k] for k in expected}, 'base': base, 'reports': checked,
            'archive_sha256': sha(Path(archive).read_bytes()), 'pass': True,
            'scope': 'archive consistency; does not itself execute a browser or certify publication'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--manifest', required=True, type=Path, help='trusted independently retained studio-version.json')
    p.add_argument('--base', required=True)
    p.add_argument('--output', type=Path)
    args = p.parse_args()
    expected = json.loads(args.manifest.read_text())
    result = audit(args.archive, {k: expected[k] for k in ('source_commit', 'bundle_sha256', 'm02_source_sha256', 'm02_revision')}, args.base)
    data = json.dumps(result, indent=2)+'\n'
    if args.output:
        args.output.write_text(data)
    print(data, end='')


if __name__ == '__main__':
    main()
