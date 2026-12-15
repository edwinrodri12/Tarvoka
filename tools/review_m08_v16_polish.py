"""Audit actual native M08 V1.6/V1.7 before/after captures; no aesthetic score."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

BASE_ARCHIVE = '116c0df2c634ef3695e7fd11536f959de96ea650030c652f63156276afb733e5'
BASE_ART = '5e705097d657b70fa86bf82bacd1ef8e8b892b550449d48f7f06d727f4d69615'
BASE_CHECKOUT = '662822a979f6bd6afb283043b5572bbbfe19c058'
CANDIDATE_CHECKOUT = '5e8ca07bc2f4abdc7a942540886ae5a89f3a743d'
CANDIDATE_ART = '902cefdeb2c3ad604c34b404b6ebb1bb86bca00e0d8ac564a5a593c12a9bb716'
CANDIDATE_TEST = '44f2b678f0c6cc3252bbd9f2ccab3dd40bfc7a7b6122e6c6829bc1ab12d1ed7b'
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


def candidate_identity(art, checkout, source=None):
    require(art == CANDIDATE_ART, 'not the exact V1.7 candidate art')
    require(checkout == CANDIDATE_CHECKOUT, 'not the exact native QA checkout')
    if source is not None:
        require(source.get(ART) == CANDIDATE_ART and source.get(TEST) == CANDIDATE_TEST,
                'not the exact candidate source/test pair')


def audit(path, archive_digest, art_digest, checkout, revised=False):
    if revised:
        candidate_identity(art_digest, checkout)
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
        if revised:
            candidate_identity(art_digest, checkout, source)
        r = json.loads(z.read('m08-native/receipt.json'))
        require(r['revision'] == '1.5' and r['variants'] == 27 and r['failures'] == 0, 'native receipt')
        require(r.get('polish_candidate') == ('1.7' if revised else '1.6'), 'candidate identity')
        require(r['counts'] == {'6':1096,'8':1232,'13':3228 if revised else 2744}, 'triangle budgets')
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


# Fixed-camera raster checks complement the hash checks. They are not an
# artistic rating and must not be used to waive a failed native/WebGL gate.
IDLE = [f'm08-native/m08-{i}.png' for i in range(4)]
MOVE = 'm08-native/m08-5.png'
DAMAGE = 'm08-native/m08-4.png'


def binary_delta(a, b, threshold=8):
    require(a.mode == b.mode == 'RGB' and a.size == b.size, 'raster shape')
    channels = ImageChops.difference(a, b).split()
    maximum = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    return maximum.point([0 if x < threshold else 255 for x in range(256)])


def area(mask):
    return mask.histogram()[255]


def silhouette(im):
    # The original four wide cameras and motion capture have flat background.
    bg = im.getpixel((0, 0))
    require(all(im.getpixel(p) == bg for p in [(im.width-1,0),(0,im.height-1),(im.width-1,im.height-1)]), 'wide capture background')
    # Exact flat background: a one-level RGB difference identifies coverage.
    # A contrast cutoff of 12 misclassifies darker hull pigments as empty.
    # Keep threshold 8 for visible texture changes, independently of coverage.
    mask = binary_delta(im, Image.new('RGB', im.size, bg), 1)
    # Fill enclosed dark hull recesses without expanding the outer outline.
    padded = Image.new('L', (im.width+2, im.height+2))
    padded.paste(mask, (1,1))
    ImageDraw.floodfill(padded, (0,0), 128)
    return padded.crop((1,1,im.width+1,im.height+1)).point([0 if x == 128 else 255 for x in range(256)])


def visual_contract(before, after, masks=None):
    masks = {} if masks is None else masks

    def mask(im):
        key = id(im)
        if key not in masks:
            masks[key] = (im, silhouette(im))
        return masks[key][1]

    report = {'idle':{}, 'bastion_control':{}}
    for name in IDLE:
        a, b = before[name], after[name]
        require(a.getpixel((0,0)) == b.getpixel((0,0)), 'background changed '+name)
        x, y = mask(a), mask(b)
        intersection = area(ImageChops.darker(x,y))
        union = area(ImageChops.lighter(x,y))
        require(union > 0 and intersection/union >= .96, 'idle silhouette drift '+name)
        require(all(abs(p-q) <= 3 for p,q in zip(x.getbbox(),y.getbbox())), 'idle bounds drift '+name)
        report['idle'][name] = {'iou':intersection/union,'old_bounds':x.getbbox(),'new_bounds':y.getbbox(),'changed_rgb':area(binary_delta(a,b))}
    for name in NAMES:
        if not name.startswith('m08-v15-bastion/bastion_'):
            continue
        count = area(binary_delta(before[name],after[name]))
        # The unmodified control is required to remain stable. Small raster
        # nondeterminism is tolerated, not whole-camera or lighting changes.
        require(count <= 750, 'unmodified Bastion control drift '+name)
        report['bastion_control'][name] = count
    a0, a1, b0, b1 = before[IDLE[0]], before[MOVE], after[IDLE[0]], after[MOVE]
    old = ImageChops.subtract(mask(a1),mask(a0))
    new = ImageChops.subtract(mask(b1),mask(b0))
    shared = ImageChops.darker(old,new)
    old_count, new_count = area(old), area(new)
    shape_change = area(ImageChops.difference(old,new))
    texture_change = area(ImageChops.darker(binary_delta(a1,b1),shared))
    require(old_count >= 500 and new_count >= old_count*.55, 'visible wake regressed')
    require(shape_change >= max(100,old_count*.05), 'wake silhouette did not change')
    require(texture_change >= 50, 'wake common-region texture did not change')
    report['wake'] = {'old_exterior':old_count,'new_exterior':new_count,'shape_change':shape_change,'shared_rgb_change':texture_change}
    for tag, frames in [('baseline',before),('candidate',after)]:
        require(area(binary_delta(frames[IDLE[0]],frames[DAMAGE])) >= 500, 'damage raster missing '+tag)
    return report


def self_test(before):
    # These are deliberate synthetic mutations of verified old screenshots,
    # never evidence that the candidate passed. All must fail closed.
    # A positive fixture exercises the whole comparator: widen and recolor
    # only the external wake, leaving every static/control capture untouched.
    # It is a synthetic fixture, not a preview or real candidate screenshot.
    hull = silhouette(before[IDLE[0]])
    moving = silhouette(before[MOVE])
    masks = {id(before[IDLE[0]]):(before[IDLE[0]],hull),id(before[MOVE]):(before[MOVE],moving)}
    wake = ImageChops.subtract(moving,hull)
    expanded = ImageChops.subtract(wake.filter(ImageFilter.MaxFilter(5)),hull)
    positive = dict(before)
    positive[MOVE] = Image.composite(Image.new('RGB',before[MOVE].size,(92,148,167)),before[MOVE],expanded)
    positive_report = visual_contract(before,positive,masks)
    negatives = []
    cases = [('unchanged candidate',dict(before))]
    shifted = dict(before)
    shifted[IDLE[0]] = ImageChops.offset(before[IDLE[0]],15,0)
    cases.append(('shifted hull',shifted))
    altered = dict(before)
    key = next(n for n in NAMES if n.startswith('m08-v15-bastion/bastion_'))
    altered[key] = ImageChops.invert(before[key])
    cases.append(('changed control',altered))
    invisible = dict(before)
    invisible[MOVE] = before[IDLE[0]]
    cases.append(('invisible wake',invisible))
    missing_damage = dict(positive)
    missing_damage[DAMAGE] = before[IDLE[0]]
    cases.append(('invisible damage',missing_damage))
    for label, frames in cases:
        try:
            visual_contract(before,frames,masks)
        except ValueError as exc:
            negatives.append({'case':label,'rejected':str(exc)})
        else:
            raise ValueError('negative fixture accepted '+label)
    exact = {ART:CANDIDATE_ART, TEST:CANDIDATE_TEST}
    candidate_identity(CANDIDATE_ART,CANDIDATE_CHECKOUT,exact)
    for label, art, commit, source in [
        ('old art',BASE_ART,CANDIDATE_CHECKOUT,exact),
        ('stale checkout',CANDIDATE_ART,BASE_CHECKOUT,exact),
        ('wrong test',CANDIDATE_ART,CANDIDATE_CHECKOUT,{**exact,TEST:'0'*64}),
        ('missing source',CANDIDATE_ART,CANDIDATE_CHECKOUT,{TEST:CANDIDATE_TEST}),
    ]:
        try:
            candidate_identity(art,commit,source)
        except ValueError as exc:
            negatives.append({'case':label,'rejected':str(exc)})
        else:
            raise ValueError('identity fixture accepted '+label)
    return {'synthetic_positive':positive_report['wake'],'negative_fixtures':negatives}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline', type=Path)
    p.add_argument('--candidate', type=Path)
    p.add_argument('--candidate-archive-sha')
    p.add_argument('--candidate-art-sha')
    p.add_argument('--candidate-checkout')
    p.add_argument('--sheet', type=Path)
    p.add_argument('--self-test', action='store_true')
    a = p.parse_args()
    bs, before = audit(a.baseline, BASE_ARCHIVE, BASE_ART, BASE_CHECKOUT)
    if a.self_test:
        print(json.dumps(self_test(before)))
    if not a.candidate:
        print(json.dumps({'baseline_verified':len(before),'checkout':BASE_CHECKOUT,'scope':'baseline archive only'}))
        return
    require(all([a.candidate_archive_sha,a.candidate_art_sha,a.candidate_checkout]), 'candidate identity required')
    require(a.candidate_art_sha != BASE_ART, 'candidate must differ')
    cs, after = audit(a.candidate,a.candidate_archive_sha,a.candidate_art_sha,a.candidate_checkout,True)
    require(set(bs)==set(cs) and {k for k in bs if bs[k]!=cs[k]}=={ART,TEST}, 'unexpected source differences')
    contract=visual_contract(before,after)
    propulsors=(180,345,530,665)
    prop_frame='m08-native/m08-7.png'
    prop_delta=area(binary_delta(before[prop_frame].crop(propulsors),after[prop_frame].crop(propulsors)))
    require(prop_delta>=1000, 'propulsor detail did not visibly change')
    contract['propulsor_closeup_changed_rgb']=prop_delta
    contract['damage_changed_rgb']={
        tag:area(binary_delta(frames[IDLE[0]],frames[DAMAGE]))
        for tag,frames in [('baseline',before),('candidate',after)]
    }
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
        draw.text((16,14),'V1.6 baseline',fill='white');draw.text((536,14),'V1.7 candidate',fill='white')
        for i,n in enumerate(selected):
            y=48+i*416
            for j,frames in enumerate([before,after]):
                im=frames[n].copy();im.thumbnail((500,375),Image.Resampling.LANCZOS)
                sheet.paste(im,(j*520+10,y))
            draw.text((16,y+380),Path(n).name,fill='white')
        sheet.save(a.sheet)
    print(json.dumps({'scope':'actual Godot captures; no aesthetic certification','frames':results,'visual_contract':contract},indent=2))


if __name__=='__main__':
    main()
