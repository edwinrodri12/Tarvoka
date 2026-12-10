"""Native control finish: geometry-independent locality and texture evidence."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter
from review_a08_ventral_service import self_test

def audit(folder):
    source=os.environ['TARVOKA_QA_SOURCE']
    r=json.loads((folder/'receipt.json').read_text())
    assert r['source_commit']==source and len(source)==40
    assert all(r[k]==v for k,v in dict(poses=918,cycles=9,new_meshes=0,new_triangles=0,
        new_materials=1,new_textures=2,failures=0).items())
    assert 0<r['cache_entries']<=4
    modes=('before','repeat','after','mask','restored')
    names={f'{m}_{i}.png' for m in modes for i in range(5)}|{'albedo.png','roughness.png'}
    assert {p.name for p in folder.glob('*.png')}==names
    images,hashes={},{}
    for name in sorted(names):
        p=folder/name
        with Image.open(p) as im:
            assert im.format=='PNG' and im.size==((128,128) if name in ('albedo.png','roughness.png') else (900,650))
            if im.mode=='RGBA':assert im.getchannel('A').getextrema()==(255,255)
            images[name]=im.convert('RGB')
        hashes[name]=hashlib.sha256(p.read_bytes()).hexdigest()
    for key in ('albedo','roughness'):
        im=images[key+'.png']
        assert len(set(im.getdata()))>=10
        assert all(a==b==c for a,b,c in im.getdata()),'unexpected color pollution'
    raster={}
    for i in range(5):
        a,repeat,b,mask,c=(images[f'{m}_{i}.png'] for m in modes)
        assert ImageChops.difference(a,repeat).getbbox() is None
        assert ImageChops.difference(a,c).getbbox() is None
        rr,gg,bb=ImageChops.difference(a,b).split()
        delta=ImageChops.lighter(ImageChops.lighter(rr,gg),bb)
        changed=delta.point(lambda v:255 if v>6 else 0)
        support=mask.convert('L').point(lambda v:255 if v>32 else 0)
        n=changed.histogram()[255]
        count=support.histogram()[255]
        stray=ImageChops.subtract(changed,support.filter(ImageFilter.MaxFilter(5))).histogram()[255]
        assert n>=100 and 100<=count<mask.width*mask.height//5 and stray==0,(i,n,count,stray)
        raster[str(i)]=dict(changed=n,mask_pixels=count,outside=stray,restored=0)
    assert raster['4']['changed']>raster['0']['changed']*2
    (folder/'raster.json').write_text(json.dumps(dict(source_commit=source,sha256=hashes,raster=raster),indent=2)+'\n')
    print('PASS A08 CONTROL SATIN LOCALITY',json.dumps(raster))

if __name__=='__main__':
    self_test()
    audit(Path('build/qa/a08-control-surface-satin'))
