"""Audit real hull-only material changes and exact restoration."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter


def compare_skin(before,repeat,after,mask_image,restored,index):
    assert ImageChops.difference(before,repeat).getbbox() is None
    assert ImageChops.difference(before,restored).getbbox() is None
    diff=ImageChops.difference(before,after)
    rr,gg,bb=diff.split()
    delta=ImageChops.lighter(ImageChops.lighter(rr,gg),bb)
    changed_mask=delta.point(lambda v:255 if v>6 else 0)
    mask=mask_image.convert('L').point(lambda v:255 if v>32 else 0)
    changed=changed_mask.histogram()[255]
    support=mask.histogram()[255]
    stray=ImageChops.subtract(changed_mask,mask.filter(ImageFilter.MaxFilter(5))).histogram()[255]
    assert stray==0,(index,'changed outside hull',stray)
    assert 100<=support<mask.width*mask.height*.90,(index,'invalid hull mask',support)
    if index==2:
        assert diff.getbbox() is None,('dorsal control changed',changed)
    else:
        assert changed>=100,(index,'invisible engraving',changed)
    return dict(changed=changed,outside=stray,restored=0,mask_pixels=support)


def self_test():
    from PIL import ImageDraw
    base=Image.new('RGB',(100,100))
    mask=base.copy()
    ImageDraw.Draw(mask).rectangle((10,10,89,89),fill='white')
    after=base.copy()
    ImageDraw.Draw(after).rectangle((25,25,44,44),fill='white')
    assert compare_skin(base,base,after,mask,base,0)['changed']==400
    assert compare_skin(base,base,base,mask,base,2)['changed']==0
    stray=after.copy();stray.putpixel((0,0),(255,0,0))
    subtle=base.copy();subtle.putpixel((25,25),(1,0,0))
    blank=base.copy()
    for repeat,candidate,m,restored,index in [
        (base,stray,mask,base,0),(subtle,after,mask,base,0),
        (base,after,mask,subtle,0),(base,subtle,mask,base,2),
        (base,after,blank,base,0),(base,base,mask,base,0)]:
        try:compare_skin(base,repeat,candidate,m,restored,index)
        except AssertionError:continue
        raise AssertionError('negative material locality fixture accepted')
    print('PASS A08 SKIN AUDITOR FIXTURES: 2 positive, 6 negative')


def audit(folder):
    source=os.environ['TARVOKA_QA_SOURCE']
    receipt=json.loads((folder/'receipt.json').read_text())
    assert len(source)==40 and all(c in '0123456789abcdef' for c in source)
    assert receipt['source_commit']==source
    expected=dict(pairs=837,cycles=9,new_meshes=0,new_triangles=0,new_materials=1,new_textures=2,failures=0)
    assert all(type(receipt[k]) is int and receipt[k]==v for k,v in expected.items())
    assert len(receipt['texels'])==2 and all(type(n) is int and 1000<n<3000 for n in receipt['texels'])
    modes=('before','repeat','after','mask','restored')
    names={f'{m}_{i}.png' for m in modes for i in range(5)}
    assert {p.name for p in folder.glob('*.png')}==names
    images,hashes={},{}
    for name in sorted(names):
        path=folder/name
        with Image.open(path) as im:
            assert im.format=='PNG' and im.size==(900,650) and im.mode in ('RGB','RGBA')
            if im.mode=='RGBA':assert im.getchannel('A').getextrema()==(255,255)
            images[name]=im.convert('RGB')
        hashes[name]=hashlib.sha256(path.read_bytes()).hexdigest()
    raster={str(i):compare_skin(*(images[f'{mode}_{i}.png'] for mode in modes),i) for i in range(5)}
    (folder/'raster.json').write_text(json.dumps(dict(source_commit=source,sha256=hashes,raster=raster),indent=2)+'\n')
    print('PASS A08 VENTRAL SKIN LOCALITY',json.dumps(raster))


if __name__=='__main__':
    self_test()
    audit(Path('build/qa/a08-ventral-skin'))
