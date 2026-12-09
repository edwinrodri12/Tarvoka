"""Check exact same-actor before/after/restored pixels and actual visible hardware masks."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter

def audit(folder):
    r=json.loads((folder/'receipt.json').read_text())
    assert r['source_commit']==os.environ['TARVOKA_QA_SOURCE'] and r['failures']==0
    assert (r['pairs'],r['new_meshes'],r['new_triangles'],r['new_textures'],r['new_materials'])==(675,4,128,0,0)
    assert 0<r['cache_entries']<=8 and r['maximum_seat_error']<0.0001 and r['min_bay_gap']>=0.0499
    names={f'{mode}_{i}.png' for mode in ('before','repeat','after','mask','restored') for i in range(4)}
    assert {p.name for p in folder.glob('*.png')}==names
    images={};hashes={}
    for name in names:
        p=folder/name
        with Image.open(p) as im:
            assert im.format=='PNG' and im.size==(900,650)
            if im.mode=='RGBA':assert im.getchannel('A').getextrema()==(255,255)
            images[name]=im.convert('RGB')
        hashes[name]=hashlib.sha256(p.read_bytes()).hexdigest()
    out={}
    for i in range(4):
        a,b=images[f'before_{i}.png'],images[f'after_{i}.png']
        for control in ('repeat','restored'):
            assert ImageChops.difference(a,images[f'{control}_{i}.png']).getbbox() is None, (i,control)
        rr,gg,bb=ImageChops.difference(a,b).split()
        d=ImageChops.lighter(ImageChops.lighter(rr,gg),bb).point(lambda v:255 if v>6 else 0)
        mask=images[f'mask_{i}.png'].convert('L').point(lambda v:255 if v>32 else 0).filter(ImageFilter.MaxFilter(5))
        outside=ImageChops.subtract(d,mask)
        changed=d.histogram()[255];stray=outside.histogram()[255]
        assert stray<=max(8,changed//100), (i,changed,stray)
        if i in (0,1,3):assert changed>=100,(i,changed)
        if i==2:assert changed<=8,('dorsal control',changed)
        out[str(i)]={'changed':changed,'outside':stray,'restored':0}
    (folder/'raster.json').write_text(json.dumps({'source_commit':r['source_commit'],'sha256':hashes,'raster':out},indent=2)+'\n')
    print('PASS A08 VENTRAL LOCALITY',json.dumps(out))

if __name__=='__main__':audit(Path('build/qa/a08-ventral-service'))
