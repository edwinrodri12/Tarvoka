"""Independent raster inventory and contact sheets for actual native 3D review."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageOps

MODES = ['bastion','standard','structural','cockpit','exhaust','neutral','wing','ventral','relief','aft','skin','dorsal','satin','restored']
ANGLES = ['front','rear','left','right','top','bottom','three_quarter']
BUDGETS = [(83,3656),(100,4132),(106,4572),(110,4820),(110,4820),(116,4988),(120,5116),(122,5372),(124,5564),(124,5564),(128,5756),(128,5756),(83,3656)]
LABELS = ['Bastion V25','A08 standard','Structural','Cockpit','Engines','Panels','Wings','Ventral','Grilles','Rails','Skin','Dorsal','Satin','Restored']


def audit(folder):
    r=json.loads((folder/'metrics.json').read_text())
    assert r['source_commit']==os.environ['TARVOKA_QA_SOURCE'] and r['failures']==0
    assert r['angles']==ANGLES and r['modes']==MODES[1:-1] and set(r['results'])==set(MODES)
    expected={f'{mode}_{angle}.png' for mode in MODES for angle in ANGLES}
    assert {p.name for p in folder.glob('*.png')}==expected
    frames={}
    hashes={}
    for mode in MODES:
        for angle in ANGLES:
            name=f'{mode}_{angle}.png'; p=folder/name
            with Image.open(p) as im:
                assert im.format=='PNG' and im.width>300 and im.height>200
                assert im.mode in ('RGB','RGBA')
                if im.mode=='RGBA': assert im.getchannel('A').getextrema()==(255,255)
                rgb=im.convert('RGB')
                assert len(rgb.getcolors(32) or [])!=1 and any(lo!=hi for lo,hi in rgb.getextrema())
                spec=r['results'][mode]['frames'][angle]
                assert rgb.size==(spec['width'],spec['height'])
                frames[mode,angle]=rgb
                hashes[name]=hashlib.sha256(p.read_bytes()).hexdigest()
    for mode,budget in zip(MODES[1:],BUDGETS):
        m=r['results'][mode]['metrics']
        assert (m['visible_meshes'],m['triangles'])==budget and m['transparent_meshes']==0
        assert r['results'][mode]['frames']==r['results']['standard']['frames']
    def delta(a,b):
        rr,gg,bb=ImageChops.difference(a,b).split()
        return sum(ImageChops.lighter(ImageChops.lighter(rr,gg),bb).histogram()[7:])
    changes={}
    for left,right in zip(MODES[1:-2],MODES[2:-1]):
        values={a:delta(frames[left,a],frames[right,a]) for a in ANGLES}
        assert max(values.values())>=20, (left,right,values)
        changes[left+' -> '+right]=values
    for angle in ANGLES:
        assert ImageChops.difference(frames['standard',angle],frames['restored',angle]).getbbox() is None,angle
    sheets=folder/'contact-sheets'; sheets.mkdir(exist_ok=True)
    for angle in ANGLES:
        sheet=Image.new('RGB',(1536,1092),'#15242d'); draw=ImageDraw.Draw(sheet)
        draw.text((14,8),'TARVOKA | '+angle.replace('_',' ').upper()+' | same test lighting; different unit silhouettes',fill='#e0e8ed')
        for i,mode in enumerate(MODES):
            x=(i%4)*384; y=28+(i//4)*266
            thumb=ImageOps.contain(frames[mode,angle],(372,232),getattr(Image,'Resampling',Image).LANCZOS)
            sheet.paste(thumb,(x+(384-thumb.width)//2,y+(232-thumb.height)//2))
            m=r['results'][mode]['metrics']
            draw.text((x+8,y+237),f'{LABELS[i]} | {m["visible_meshes"]} meshes / {m["triangles"]} tris',fill='#e0e8ed')
        sheet.save(sheets/(angle+'.png'))
        focus=Image.new('RGB',(1536,560),'#15242d'); d=ImageDraw.Draw(focus)
        d.text((14,8),'TARVOKA | '+angle.replace('_',' ').upper()+' | Bastion reference / A08 standard / dorsal / satin',fill='#e0e8ed')
        for i,mode in enumerate(('bastion','standard','dorsal','satin')):
            x=(i%2)*768;y=28+(i//2)*266
            thumb=ImageOps.contain(frames[mode,angle],(748,232),getattr(Image,'Resampling',Image).LANCZOS)
            focus.paste(thumb,(x+(768-thumb.width)//2,y+(232-thumb.height)//2))
            m=r['results'][mode]['metrics']
            d.text((x+12,y+237),f'{mode} | {m["visible_meshes"]} meshes / {m["triangles"]} tris',fill='#e0e8ed')
        focus.save(sheets/(angle+'-final.png'))
    receipt={'source_commit':r['source_commit'],'frames':len(frames),'sha256':hashes,'changes':changes,'art_score':None}
    (folder/'raster.json').write_text(json.dumps(receipt,indent=2)+'\n')
    print('PASS A08 TWELVE FINISH RASTER: 98 exact PNGs, fourteen contact sheets, eleven visible transitions and seven restored frames',json.dumps(changes))


if __name__=='__main__': audit(Path('build/qa/a08-twelve-finish-matrix'))
