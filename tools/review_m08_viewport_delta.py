"""Independent raster gate for allowlisted archived M08 V1.5 production candidates.

The recorded layout has a left-aligned native viewport; this is not a general
viewport-origin detector, browser replay, or live deployment certification.
"""
import hashlib
import io
import json
import math
import sys
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageChops

ARCHIVES = {
    '04a1f53c001972411f8d6ae2c9d96cddd3fd6ff5ff9b7547f8513d71c423b042': (
        '61c9a13b32b2383bdc2dc48a95d3770239c5a4b6',
        '160175c1ede9eaeb24d851182f4657c9c259361b045b8f50437c5f492b502e93'),
    '992c0f2f406cfb35e86308abdd2b47283bcdf2e74447b843eb90116db93bb63a': (
        'bd44e4aa4aacfb5f0d659682e441755eeb60c350',
        '40e32d19332b693b0380f6407a1653f4145111edacedfc83c9594bfa4a4c9486'),
}
# Exact observed left-aligned viewport geometry, not an assumed future layout.
LAYOUTS = {1280: (720, 966), 844: (390, 530)}
PREFIX = 'm08-browser/'


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def image(data, row):
    need(sha(data) == row['png_sha256'], 'PNG digest')
    with Image.open(io.BytesIO(data)) as im:
        need(im.format == 'PNG' and im.size == (row['width'], row['height']), 'PNG geometry')
        rgba = im.convert('RGBA')
        need(rgba.getchannel('A').getextrema() == (255, 255), 'PNG opacity')
        rgb = rgba.convert('RGB')
    need(sha(rgb.tobytes()) == row['rgb_sha256'], 'RGB digest')
    return rgb


def model_bounds(row):
    width = row['width']
    need(width in LAYOUTS, 'unknown layout')
    height, viewport_width = LAYOUTS[width]
    d = row['direct']
    need(row['height'] == height and d['viewport_width'] == viewport_width and d['viewport_height'] == height, 'archived viewport geometry')
    e = d['envelope']
    l, t, r, b = (e[k] for k in ('left', 'top', 'right', 'bottom'))
    need(all(type(x) in (float, int) and math.isfinite(x) for x in (l,t,r,b)) and 0 <= l < r <= 1 and 0 <= t < b <= 1, 'invalid envelope')
    bounds = (math.ceil(l * viewport_width), math.ceil(t * height), math.floor(r * viewport_width), math.floor(b * height))
    need(bounds[0] < bounds[2] and bounds[1] < bounds[3], 'empty envelope')
    return bounds


def raster_delta(a, b, bounds):
    need(a.mode == b.mode == 'RGB' and a.size == b.size, 'raster geometry')
    l,t,r,bottom = bounds
    need(0 <= l < r <= a.width and 0 <= t < bottom <= a.height, 'raster bounds')
    delta = ImageChops.difference(a.crop(bounds), b.crop(bounds))
    red,green,blue = delta.split()
    pixels = delta.width * delta.height - ImageChops.lighter(ImageChops.lighter(red,green),blue).histogram()[0]
    need(pixels > 0, 'no changed model-envelope pixels')
    return {'bounds': list(bounds), 'changed_rgb_pixels': pixels, 'area': delta.width * delta.height}


def review(files, checkout, bundle):
    rows = json.loads(files[PREFIX+'report.json'])
    need(isinstance(rows,list) and len(rows)==4, 'four cases required')
    seen = {}
    for row in rows:
        need(row['source_commit']==checkout and row['bundle_sha256']==bundle and row['errors']==[], 'archived case identity')
        key = (row['width'], row['stage'])
        need(key[0] in LAYOUTS and key[1] in (0,3) and key not in seen, 'case coverage')
        need(row['direct']['stage']==row['stage'] and row['direct']['revision']=='1.5', 'model revision/stage')
        seen[key] = (model_bounds(row), image(files[f'{PREFIX}m08-{key[0]}-D{key[1]}.png'], row))
    result = {}
    for w in LAYOUTS:
        bounds,a = seen[(w,0)]
        other,b = seen[(w,3)]
        need(bounds==other, 'D0/D3 envelope differs')
        result[str(w)] = raster_delta(a,b,bounds)
        # A synthetic full-screen change outside the model envelope must fail.
        fake = b.copy(); fake.paste(a.crop(bounds), bounds)
        need(ImageChops.difference(a,fake).getbbox() is not None, 'negative fixture lacks outside change')
        try:
            raster_delta(a,fake,bounds)
        except ValueError as ex:
            need(str(ex)=='no changed model-envelope pixels', 'unexpected rejection')
        else:
            raise AssertionError('outside-only change accepted')
    return {'scope':'exact archived candidate, model envelope raster delta only, not live or hardware', 'source_commit':checkout,'bundle_sha256':bundle,'views':result,'outside_only_negative_cases':2}


def main():
    p=Path(sys.argv[1]); data=p.read_bytes()
    digest=sha(data)
    need(digest in ARCHIVES,'archive digest not allowlisted')
    checkout,bundle=ARCHIVES[digest]
    with ZipFile(io.BytesIO(data)) as z:
        names=[f.filename for f in z.infolist() if not f.is_dir()]
        need(len(names)==len(set(names)) and z.testzip() is None,'archive inventory/CRC')
        files={name:z.read(name) for name in names if name.startswith(PREFIX)}
    print(json.dumps(review(files,checkout,bundle),indent=2))


if __name__=='__main__':
    main()
