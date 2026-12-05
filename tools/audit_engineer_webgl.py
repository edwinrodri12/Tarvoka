"""Replay the actual G05 V19 Studio browser artifact (not a live deployment check)."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

SIZES = {'g05-v17-real-webgl.png': (1280, 720),
         'g05-lod8-desktop.png': (1280, 720), 'g05-lod8-mobile.png': (844, 390)}
PARTS = {f'{name}_{side}': n for name, n in (
    ('V2_OrejeraMoldeada', 168), ('V7_PunteraBotaReforzada', 168),
    ('V7_ProteccionOido', 216), ('V9_CubiertaAuricularPerfil', 216)) for side in (-1, 1)}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    out = {}
    for key, value in pairs:
        need(key not in out, 'duplicate JSON key: ' + key)
        out[key] = value
    return out


def entry(row, lod):
    i, m = row['info'], row['menu']
    need(row['errors'] == [] and i['role'] == 'infantry_engineer' and
         i['engineer_art_revision'] == 'V19' and i['engineer_compact_arms'] is True and
         i['engineer_compact_hands'] is True and i['transparent_meshes'] == [], 'wrong G05 identity')
    expected = (226, 33068, 480) if lod == 8 else (311, 95912, 0)
    fields = ('visible_meshes', 'visible_triangles', 'optimized_accessory_saving')
    need(all(type(i[k]) is int for k in (*fields, 'lod', 'damage_stage', 'faction')) and
         tuple(i[k] for k in fields) == expected and i['lod'] == lod and
         i['damage_stage'] == i['faction'] == 0, 'wrong runtime LOD geometry')
    if lod == 8:
        need(i['accessory_triangles'] == PARTS and
             all(type(v) is int for v in i['accessory_triangles'].values()), 'wrong actual accessories')
    b = m['bounds']
    need(m['open'] is False and m['badge'] is True and m['expanded_and_collapsed'] is True and
         m['navCount'] >= 6 and m['outsideNavs'] == 0 and
         {'batalla/', 'batalla-g09/', 'apc/'}.issubset(m['links']) and
         0 <= b['x'] <= 20 and 0 <= b['y'] <= 20 and
         0 < b['width'] <= 220 and 0 < b['height'] <= 45, 'compact menu regression')


def raster(payload, name, lod):
    with Image.open(io.BytesIO(payload)) as raw:
        need(raw.format == 'PNG' and raw.size == SIZES[name] and raw.mode in ('RGB', 'RGBA'),
             'invalid browser PNG: ' + name)
        if raw.mode == 'RGBA':
            need(raw.getchannel('A').getextrema() == (255, 255), 'nonopaque screenshot')
        image = raw.convert('RGB')
    w, h = image.size
    # Fixed capture contract: right control panel is about 314 px wide.
    # Omit its entire region and the top 50 px compact navigation.
    canvas = image.crop((0, 50, w-320, h))
    bg = canvas.getpixel((0, canvas.height-1))
    need(all(abs(a-b) <= 3 for a,b in zip(bg, canvas.getpixel((canvas.width-1, 0)))),
         'unexpected capture background or control-panel overlap')
    delta = ImageChops.difference(canvas, Image.new('RGB', canvas.size, bg))
    red, green, blue = delta.split()
    mask = ImageChops.lighter(ImageChops.lighter(red, green), blue).point(lambda n: 255 if n > 18 else 0)
    bounds = mask.getbbox()
    need(bounds is not None, 'no visible character in canvas')
    x0, y0, x1, y1 = bounds
    count = mask.histogram()[255]
    fraction = (y1-y0)/h
    lo, hi = (0.15, 0.40) if lod == 8 else (0.45, 0.80)
    need(lo <= fraction <= hi and 10 < x0 < x1 < canvas.width-10 and
         10 < y0 < y1 < canvas.height-10 and
         0.30 <= (x0+x1)/(2*canvas.width) <= 0.70 and
         count >= (x1-x0)*(y1-y0)*0.20, 'wrong or clipped character framing: ' + name)
    return {'sha256': hashlib.sha256(payload).hexdigest(), 'foreground_pixels': count,
            'bounds': [x0, y0+50, x1, y1+50], 'height_fraction': fraction}


def audit(path, expected_commit, expected_helper):
    need(re.fullmatch(r'[0-9a-f]{40}', expected_commit) and
         re.fullmatch(r'[0-9a-f]{64}', expected_helper), 'invalid expected provenance')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None and
             {n for n in names if n.endswith('.png')} == set(SIZES), 'wrong archive integrity or PNG coverage')
        hero = json.loads(z.read('report.json'), object_pairs_hook=unique)
        tactical = json.loads(z.read('lod8-report.json'), object_pairs_hook=unique)
        need(hero['source_commit'] == tactical['source_commit'] == expected_commit and
             hero['expected_revision'] == 'V19' and tactical['helper_sha256'] == expected_helper,
             'wrong browser source provenance')
        entry(hero, 13)
        rows = tactical['rows']
        need(len(rows) == 2 and {r['name'] for r in rows} == {'desktop', 'mobile'}, 'wrong viewport coverage')
        for row in rows:
            entry(row, 8)
        result = {name: raster(z.read(name), name, 13 if name.startswith('g05-v17') else 8) for name in SIZES}
        need(abs(result['g05-lod8-desktop.png']['height_fraction']-
                 result['g05-lod8-mobile.png']['height_fraction']) <= 0.06,
             'inconsistent tactical viewport scale')
    return {'source_commit': expected_commit, 'helper_sha256': expected_helper, 'views': result,
            'pass': True, 'scope': 'archived V19 browser evidence; not public deployment or Android FPS'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--expected-helper', required=True)
    args = parser.parse_args()
    print(json.dumps(audit(args.archive, args.expected_commit, args.expected_helper), indent=2, sort_keys=True))
