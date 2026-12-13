#!/usr/bin/env python3
"""Independent PNG, provenance and native pointer evidence gate."""
import hashlib,json,math,os
from pathlib import Path
from PIL import Image,ImageChops
p=Path('build/qa/guard-body-preset-webgl')
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
m=json.loads((p/'studio-version.json').read_text())
r=json.loads((p/'report.json').read_text())
assert m['source_commit']==r['source_commit']==os.environ['GITHUB_SHA']
assert m['bundle_sha256']==r['bundle_sha256']==digest(p/'index.pck')
assert m['guard_preset_replay_sha256']==digest(Path('tools/check_guard_body_preset_webgl.cjs'))
assert m['guard_preset_audit_sha256']==digest(Path(__file__))
assert [(x['width'],x['height'],x['mobile']) for x in r['rows']]==[(1280,720,False),(844,390,True)]
steps=['original','full','restored','arm','mixed_full','mixed_restored','final']
for row in r['rows']:
    w,h=row['width'],row['height']
    assert row['errors']==[]
    holder=row['holder']
    assert len(holder)==4 and all(math.isfinite(v) and 0<=v<=1 for v in holder)
    box=(math.ceil(holder[0]*w),math.ceil(holder[1]*h),math.floor(holder[2]*w),math.floor(holder[3]*h))
    assert box[0]<box[2] and box[1]<box[3]
    frames=row['frames']
    assert [x['name'] for x in frames]==steps
    assert [x['mask'] for x in frames]==[0,4095,0,2048,4095,2048,0]
    assert [x['preset_active'] for x in frames]==[False,True,False,False,True,False,False]
    assert [x['triangles'] for x in frames]==[5508,5720,5508,5508,5720,5508,5508]
    images=[]
    for i,f in enumerate(frames):
        assert f['file']==f"{w}x{h}_{steps[i]}.png" and digest(p/f['file'])==f['sha256']
        with Image.open(p/f['file']) as im:
            assert im.format=='PNG' and im.size==(w,h)
            images.append(im.convert('RGBA').crop(box))
        delta=ImageChops.difference(images[0],images[-1]).split()
        d=delta[0]
        for ch in delta[1:]:d=ImageChops.lighter(d,ch)
        count=sum(d.histogram()[1:])
        assert count==f['changed']
        assert (count==0 if f['mask']==0 else count>=16)
        if i:
            q=f['receipt']
            assert q['actor']==row['owner'] and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport'))
        else:assert f['receipt'] is None
    assert images[1].tobytes()==images[4].tobytes()
    assert images[3].tobytes()==images[5].tobytes()
    assert len(images[0].getcolors(1000000))>=32
    inp=row['input']
    assert sum(e['trusted'] and e['target']=='CANVAS' and e['kind']==('touchstart' if row['mobile'] else 'pointerdown') for e in inp)>=6
    if row['mobile']:assert any(e['trusted'] and e['target']=='CANVAS' and e['kind']=='touchmove' for e in inp)
print('PASS independent Guard preset raster and pointer audit')
