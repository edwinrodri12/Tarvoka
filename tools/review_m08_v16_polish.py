"""Audit actual native M08 before/after captures; no aesthetic score."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

BASE_ARCHIVE = '665bd343e4d152765e887dddad61df87384636133c99f3a54cfa2a4fc02543dd'
BASE_ART = '406a575b7578c67d663230bacaa02e517ef2c33576e24faba0b88c59d0a41803'
BASE_CHECKOUT = '984d0fcf259d8e6eb2f01bda5f34c5ce3c1d1046'
ART = 'scripts/ui/M08SurfaceDroneV1.gd'
TEST = 'tests/test_m08_surface_drone_v1.gd'
NAMES = [f'm08-native/m08-{i}.png' for i in range(10)]
NAMES += [f'm08-v15-bastion/{tag}_D{stage}_{i}.png' for tag in ['bastion','candidate'] for stage in [0,3] for i in range(3)]
NAMES += ['m08-tactical/m08-battle-fleet.png']


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def audit(path, archive_digest, art_digest, checkout, revised=False):
    require(re.fullmatch(r'[0-9a-f]{64}', archive_digest) is not None, 'archive digest format')
    require(re.fullmatch(r'[0-9a-f]{64}', art_digest) is not None, 'art digest format')
    require(re.fullmatch(r'[0-9a-f]{40}', checkout) is not None, 'checkout format')
    data = Path(path).read_bytes()
    require(sha(data) == archive_digest, 'archive digest')
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        require(len(z.namelist()) == len(set(z.namelist())), 'duplicate archive entries')
        require(z.testzip() is None, 'ZIP CRC')
        require(z.read('m08-combined/checkout.txt').decode().strip() == checkout, 'checkout')
        lines = z.read('m08-combined/source-sha256.txt').decode().splitlines()
        source = {line.split()[1]: line.split()[0] for line in lines}
        require(len(source) == len(lines) and source.get(ART) == art_digest, 'source identity')
        r = json.loads(z.read('m08-native/receipt.json'))
        require(r['revision'] == '1.5' and r['variants'] == 27 and r['failures'] == 0, 'native receipt')
        require(r.get('polish_candidate') == ('1.6' if revised else None), 'candidate identity')
        require(r['counts'] == {'6':1096,'8':1232,'13':2744 if revised else 2680}, 'triangle budgets')
        require(set(r['frames']) == {Path(n).name for n in NAMES[:10]}, 'native frame inventory')
        hashes = json.loads(z.read('m08-combined/rgb-audit.json'))
        require(set(hashes) == set(NAMES), 'RGB audit inventory')
        frames = {}
        for name in NAMES:
            b = z.read(name)
            require(sha(b) == hashes[name]['png'], 'PNG digest '+name)
            if name in NAMES[:10]:
                require(sha(b) == r['frames'][Path(name).name], 'native receipt PNG '+name)
            im = Image.open(io.BytesIO(b)).convert('RGBA')
            require(im.size == ((900,650) if name.startswith('m08-tactical') else (1000,750)), 'frame size '+name)
            require(im.getchannel('A').getextrema() == (255,255), 'nonopaque frame '+name)
            im = im.convert('RGB')
            require(sha(im.tobytes()) == hashes[name]['rgb'], 'RGB digest '+name)
            frames[name] = im
    return source, frames


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline', type=Path)
    p.add_argument('--candidate', type=Path)
    p.add_argument('--candidate-archive-sha')
    p.add_argument('--candidate-art-sha')
    p.add_argument('--candidate-checkout')
    p.add_argument('--sheet', type=Path)
    a = p.parse_args()
    bs, before = audit(a.baseline, BASE_ARCHIVE, BASE_ART, BASE_CHECKOUT)
    if not a.candidate:
        print(json.dumps({'baseline_verified':len(before),'checkout':BASE_CHECKOUT,'scope':'baseline archive only'}))
        return
    require(all([a.candidate_archive_sha,a.candidate_art_sha,a.candidate_checkout]), 'candidate identity required')
    require(a.candidate_art_sha != BASE_ART, 'candidate must differ')
    cs, after = audit(a.candidate,a.candidate_archive_sha,a.candidate_art_sha,a.candidate_checkout,True)
    require(set(bs)==set(cs) and {k for k in bs if bs[k]!=cs[k]}=={ART,TEST}, 'unexpected source differences')
    results={}
    for n in NAMES:
        d=ImageChops.difference(before[n],after[n])
        changes=sum(max(pixel)>=8 for pixel in d.getdata())
        results[n]={'changed_rgb_pixels_threshold8':changes,'identical':d.getbbox() is None}
    require(any(results[n]['changed_rgb_pixels_threshold8']>0 for n in NAMES[:10]), 'no visible candidate difference')
    if a.sheet:
        selected=[NAMES[i] for i in [0,2,3,4,5,6,7,9]]
        sheet=Image.new('RGB',(1040,48+len(selected)*416),'#17232b')
        draw=ImageDraw.Draw(sheet)
        draw.text((16,14),'V1.5 baseline',fill='white');draw.text((536,14),'V1.6 candidate',fill='white')
        for i,n in enumerate(selected):
            y=48+i*416
            for j,frames in enumerate([before,after]):
                im=frames[n].copy();im.thumbnail((500,375),Image.Resampling.LANCZOS)
                sheet.paste(im,(j*520+10,y))
            draw.text((16,y+380),Path(n).name,fill='white')
        sheet.save(a.sheet)
    print(json.dumps({'scope':'actual Godot captures; no aesthetic certification','frames':results},indent=2))


if __name__=='__main__':
    main()
