#!/usr/bin/env python3
"""Verify the exact archived M06 pre-publication/public WebGL evidence pair.

Does not contact the public site or execute a new browser session.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import zipfile
from collections import Counter
from PIL import Image, ImageChops

SOURCE = '66acf4a7a2bd46bf085473af66abae6e07bab840'
BUNDLE = 'cd3f646aa24590cab0375c88f30f71a39f7b3ee4b88d70adc862a7406f9770f3'
CASES = (
    ('5513043bafe49655a29cd88ef375b261d60dcf271189916246d828e499b2b07d', 'http://127.0.0.1:8146/index.pck'),
    ('dab60d4372d11067a046c1645dcb45ae13804aa17ae7728393fba71a6b9a7b7e', 'https://edwinrodri12.github.io/Tarvoka/index.pck'),
)
LAYOUTS = {'m06': (1280, 720, False), 'submarino': (844, 390, True)}
PHASES = {'idle','move','attack','impact','surface','d2','d3','restored'}
STABLE = {'idle','surface','restored'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def read_evidence(names, read, url):
    r = json.loads(read('receipt.json'))
    manifest = r['manifest']
    require(manifest['source_commit']==SOURCE and manifest['bundle_sha256']==BUNDLE and manifest['m06_revision']=='1.5.8', 'Source/bundle identity')
    require(Counter(x['result'] for x in r['trace'])=={'confirmed':36,'scroll':5}, 'Interaction trace coverage')
    require(len(r['reports'])==2 and {x['alias'] for x in r['reports']}==set(LAYOUTS), 'Layout inventory')
    frames = {}
    for row in r['reports']:
        alias = row['alias']
        width,height,touch = LAYOUTS[alias]
        require((row['width'],row['height'],row['touch'])==(width,height,touch), 'Layout dimensions')
        require(row['transfer']=={'url':url,'sha256':BUNDLE,'bytes':63659200}, 'PCK transfer')
        render = row['render']
        require(render['contexts']==1 and render['lost']==0 and render['delta']>0, 'WebGL context/draws')
        require(set(row['heldPhases'])=={'move','attack','impact'}, 'Held phases')
        for v in row['heldPhases'].values():
            require(0<v['phase']<1 and v['draws_after']>v['draws_before'] and v['receipt']['paused'] is True, 'Held phase/draw receipt')
        require(set(row['frames'])==PHASES, 'Frame inventory')
        for phase, fr in row['frames'].items():
            name = f'{alias}-{phase}.png'
            require(name in names, 'Missing frame')
            raw = read(name)
            require(sha(raw)==fr['frame'], 'PNG hash mismatch')
            with Image.open(io.BytesIO(raw)) as src:
                require(src.format=='PNG' and src.size==(width,height), 'PNG dimensions')
                im = src.convert('RGBA')
            x,y,w,h = fr['crop']
            require(all(type(v) is int for v in (x,y,w,h)) and 0<=x<x+w<=width and 0<=y<y+h<=height, 'Viewport crop')
            require(sha(im.crop((x,y,x+w,y+h)).tobytes())==fr['viewport'], 'Viewport hash mismatch')
            frames[name] = (raw, im, tuple(fr['crop']),phase)
        require(row['frames']['surface']['viewport']==row['frames']['restored']['viewport'], 'Restoration pixels')
    require({n for n in names if n.endswith('.png')}==set(frames), 'Unexpected PNG inventory')
    return r, frames


def load(path, case):
    digest,url=case
    raw=Path(path).read_bytes()
    require(sha(raw)==digest, 'Archive SHA256')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=z.namelist()
        require(len(names)==len(set(names)) and z.testzip() is None, 'Archive CRC/inventory')
        return read_evidence(names,z.read,url)


def compare(a,b):
    ra,fa=a; rb,fb=b
    require(ra['manifest']==rb['manifest'] and ra['trace']==rb['trace'], 'Manifest or interaction trace changed')
    require(set(fa)==set(fb), 'Frame pair inventory')
    stable, dynamic = [], []
    for name in sorted(fa):
        raw,im,crop,phase=fa[name]
        other,im2,crop2,phase2=fb[name]
        require(crop==crop2 and phase==phase2 and im.size==im2.size, 'Frame pair geometry')
        diff=ImageChops.difference(im.convert('RGB'),im2.convert('RGB')).getbbox()
        if phase in STABLE:
            require(raw==other and diff is None, 'Stable frame changed: '+name)
            stable.append(name)
        else:
            x,y,w,h=crop
            require(diff is not None and x<=diff[0]<=diff[2]<=x+w and y<=diff[1]<=diff[3]<=y+h, 'Dynamic difference outside model viewport: '+name)
            dynamic.append({'name':name,'difference_bounds':diff})
    return {'status':'PASS','source':SOURCE,'bundle':BUNDLE,'trace_events':len(ra['trace']),
            'png_and_viewport_hashes_verified':len(fa)+len(fb),'stable_pairs':stable,
            'dynamic_pairs':dynamic,'new_browser_session':False,'production_approved':False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('predeploy');p.add_argument('public')
    args=p.parse_args()
    print(json.dumps(compare(load(args.predeploy,CASES[0]),load(args.public,CASES[1])),indent=2))
    return 0


if __name__=='__main__':
    raise SystemExit(main())
