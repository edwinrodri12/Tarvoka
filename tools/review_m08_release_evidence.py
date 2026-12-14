"""Audit the exact V1.5 combined and motion CI captures, without running Godot."""
import argparse
import hashlib
import io
import json
import re
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageChops

LIMIT = 128 * 1024 * 1024
COMBINED = 'm08-combined/'
MOTION = 'm08-confirmed-motion/'
LIVE = {f'm08-live/live-{s}.png' for s in ('move', 'settled', 'consumed', 'ai-consumed')}
NATIVE = {f'm08-native/m08-{i}.png' for i in range(10)}
COMPARISON = {f'm08-v15-bastion/{m}_D{d}_{i}.png' for m in ('bastion','candidate') for d in (0,3) for i in range(3)}
STILL = NATIVE | COMPARISON | {'m08-tactical/m08-battle-fleet.png'}
ART = 'scripts/ui/M08SurfaceDroneV1.gd'
MARKERS = {'surface_drone_v1':'PASS M08 V1.5:', 'studio_controls_v1':'PASS M08 studio controls:', 'studio_frame_v1':'PASS M08 frame:', 'tactical_model_v1':'PASS M08 tactical map:', 'bastion_comparison':'PASS M08 Bastion comparison:', 'confirmed_motion_v1':'PASS M08 confirmed motion:', 'live_map_v1':'PASS M08 live map:'}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_zip(path, expected):
    need(path.stat().st_size <= LIMIT, 'ZIP size')
    data = path.read_bytes()
    need(sha(data) == expected, 'ZIP SHA256')
    with ZipFile(io.BytesIO(data)) as z:
        files = [f for f in z.infolist() if not f.is_dir()]
        names = [f.filename for f in files]
        need(len(names) == len(set(names)) <= 100, 'ZIP inventory')
        need(all('\\' not in n and all(p not in ('','.','..') for p in n.split('/')) for n in names), 'ZIP path')
        need(sum(f.file_size for f in files) <= LIMIT and z.testzip() is None, 'ZIP bounds/CRC')
        return {f.filename:z.read(f) for f in files}


def sources(data):
    result = {}
    for line in data.decode().splitlines():
        digest, path = line.split(maxsplit=1)
        need(re.fullmatch('[0-9a-f]{64}', digest) and path not in result, 'source record')
        result[path] = digest
    return result


def frame(data, size):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format == 'PNG' and im.size == size, 'PNG format/size')
        rgba = im.convert('RGBA')
        need(rgba.getchannel('A').getextrema() == (255,255), 'PNG alpha')
        rgb = rgba.convert('RGB')
        need(any(lo != hi for lo,hi in rgb.getextrema()), 'uniform frame')
        return {'png':sha(data),'rgb':sha(rgb.tobytes())}, rgb


def check_log(data, marker):
    log = data.decode()
    need(marker in log and not re.search(r'SCRIPT ERROR:|ERROR:|Parse Error:|FAIL M08',log), 'native log '+marker)


def review(combined, motion, commit, art_digest):
    need(re.fullmatch('[0-9a-f]{40}',commit), 'commit format')
    for files,prefix in ((combined,COMBINED),(motion,MOTION)):
        need(files[prefix+'checkout.txt'].decode().strip()==commit,'checkout '+prefix)
    cs = sources(combined[COMBINED+'source-sha256.txt'])
    ms = sources(motion[MOTION+'source-sha256.txt'])
    overlap = set(cs)&set(ms)
    required = {ART,'scripts/ui/M08BattleMotionV1.gd','scripts/ui/M08BattleReceiptsV1.gd','scripts/ui/BattleTerrain3D.gd','tests/test_m08_confirmed_motion_v1.gd','tests/test_m08_live_map_v1.gd'}
    need(overlap == required and all(cs[p]==ms[p] for p in overlap), 'source overlap')
    need(cs[ART]==art_digest, 'approved art SHA256')
    need('scripts/ui/Battle3DMapView.gd' in ms,'live map source')
    for k,v in MARKERS.items():
        check_log(combined[COMBINED+k+'.log'],v)
    check_log(motion[MOTION+'native.log'], MARKERS['confirmed_motion_v1'])
    check_log(motion[MOTION+'live.log'], MARKERS['live_map_v1'])
    r=json.loads(combined['m08-native/receipt.json'])
    need(r['revision']=='1.5' and r['failures']==0 and r['variants']==27 and r['counts']=={'6':1096,'8':1232,'13':2680},'native receipt')
    need({n.rsplit('/',1)[1] for n in NATIVE}==set(r['frames']),'native receipt frames')
    need({n for n in combined if n.endswith('.png')}==STILL|LIVE,'combined PNG inventory')
    need({n for n in motion if n.endswith('.png')}==LIVE,'motion PNG inventory')
    a=json.loads(combined[COMBINED+'rgb-audit.json'])
    b=json.loads(motion['m08-live/rgb-audit.json'])
    need(set(a)==STILL and set(b)=={n.rsplit('/',1)[1] for n in LIVE},'audit inventory')
    result={}
    for n in sorted(STILL|LIVE):
        size=(900,650) if n.startswith(('m08-live/','m08-tactical/')) else (1000,750)
        f,_=frame(combined[n],size)
        if n in STILL:
            need(f==a[n],'combined raster digest '+n)
        if n in NATIVE:
            need(f['png']==r['frames'][n.rsplit('/',1)[1]],'native receipt digest '+n)
        result[n]=f
    need(len({result[n]['rgb'] for n in STILL})==23,'duplicate inspection frame')
    differences={}
    for n in sorted(LIVE):
        f,x=frame(motion[n],(900,650))
        need(f==b[n.rsplit('/',1)[1]],'motion raster digest '+n)
        _,y=frame(combined[n],(900,650))
        delta=ImageChops.difference(x,y)
        count=sum(1 for p in delta.getdata() if p!=(0,0,0))
        differences[n]={'same_png':f['png']==result[n]['png'],'changed_rgb_pixels':count,'bbox':delta.getbbox()}
    return {'scope':'offline cross-proof of two CI runs, not deployment or device runtime','checkout':commit,'approved_art_sha256':art_digest,'shared_source_count':len(overlap),'combined_frames':len(result),'motion_frames':len(LIVE),'frames':result,'cross_run_differences':differences}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('combined','motion'):
        p.add_argument(name,type=Path);p.add_argument(name+'_sha256')
    p.add_argument('commit');p.add_argument('art_sha256')
    a=p.parse_args()
    print(json.dumps(review(load_zip(a.combined,a.combined_sha256),load_zip(a.motion,a.motion_sha256),a.commit,a.art_sha256),indent=2))

if __name__=='__main__':
    main()
