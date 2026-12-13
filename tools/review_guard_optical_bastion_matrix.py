"""Audit actual native PNGs and create per-faction contact sheets, no subjective scores."""
import hashlib,json,os
from pathlib import Path
from PIL import Image,ImageChops,ImageDraw,ImageOps
MODES=('base','optical','restored')
VIEWS=('body','face')
def audit(folder):
    r=json.loads((folder/'metrics.json').read_text())
    assert r['source_commit']==os.environ['TARVOKA_QA_SOURCE'] and r['failures']==0 and r['frames']==50
    rows=r['rows']; assert [x['faction'] for x in rows]==list(range(8)) and len({x['color'] for x in rows})==8
    expected={f'bastion_{v}.png' for v in VIEWS}|{f'f{f}_{m}_{v}.png' for f in range(8) for m in MODES for v in VIEWS}
    assert {p.name for p in folder.glob('*.png')}==expected
    images={}; hashes={}; differences={}
    def load(name,info):
        path=folder/(name+'.png')
        with Image.open(path) as im:
            assert im.format=='PNG' and im.size==(info['width'],info['height']) and im.width>300 and im.height>200
            a=im.convert('RGBA'); assert a.getchannel('A').getextrema()==(255,255)
            assert any(lo<hi for lo,hi in a.convert('RGB').getextrema())
            images[name]=a.convert('RGB')
        hashes[path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
    for view in VIEWS:load('bastion_'+view,r['bastion']['frames'][view])
    for row in rows:
        faction=row['faction']; modes=row['modes']; assert set(modes)==set(MODES) and row['restored'] is True
        base=modes['base']['metrics']
        for mode in MODES:
            m=modes[mode]['metrics']
            assert all(m[k]==base[k] for k in ('triangles','meshes','transparent_meshes','normal_mapped_meshes')) and m['transparent_meshes']==0
            if mode=='optical':
                assert m['unique_textures']==base['unique_textures']+2 and m['image_payload_bytes']==base['image_payload_bytes']+174764
                assert base['materials']<=m['materials']<=base['materials']+1
            else:assert m==base
            for v in VIEWS:
                info=modes[mode]['frames'][v]; old=modes['base']['frames'][v]
                assert all(info[k]==old[k] for k in ('camera','size','width','height'))
                load(f'f{faction}_{mode}_{v}',info)
        for left,right in (('base','optical'),('optical','restored')):
            for v in VIEWS:
                a,b=(images[f'f{faction}_{m}_{v}'] for m in (left,right))
                channels=ImageChops.difference(a,b).split()
                delta=ImageChops.lighter(ImageChops.lighter(channels[0],channels[1]),channels[2])
                bbox=delta.getbbox(); n=sum(delta.histogram()[1:])
                assert bbox is not None and n>=16,(faction,left,right,v,n)
                ra=modes[left]['frames'][v]['head_rect']; rb=modes[right]['frames'][v]['head_rect']
                region=(max(0,min(ra[0],rb[0])),max(0,min(ra[1],rb[1])),min(a.width,max(ra[2],rb[2])),min(a.height,max(ra[3],rb[3])))
                assert region[0]<=bbox[0]<bbox[2]<=region[2] and region[1]<=bbox[1]<bbox[3]<=region[3],(faction,left,right,v,bbox,region)
                differences[f'{faction}/{left}/{right}/{v}']={'pixels':n,'bbox':bbox}
        for v in VIEWS:assert images[f'f{faction}_base_{v}'].tobytes()==images[f'f{faction}_restored_{v}'].tobytes(),(faction,v,'restore')
    for v in VIEWS:
        assert len({hashes[f'f{f}_{m}_{v}.png'] for f in range(8) for m in ('base','optical')})==16
    sheets=folder/'contact-sheets'; sheets.mkdir(exist_ok=True)
    for row in rows:
        faction=row['faction']; sheet=Image.new('RGB',(1600,560),'#15242d'); draw=ImageDraw.Draw(sheet)
        draw.text((12,9),f'GUARD G01 | faction {faction} | {row["color"]} | fixed lighting, normalized framing (not physical scale)',fill='#e0e8ed')
        for col,mode in enumerate(('bastion',)+MODES):
            for idx,v in enumerate(VIEWS):
                name=f'bastion_{v}' if mode=='bastion' else f'f{faction}_{mode}_{v}'
                image=ImageOps.contain(images[name],(390,234))
                x=col*400; y=30+idx*260
                sheet.paste(image,(x+(400-image.width)//2,y+(234-image.height)//2))
                draw.text((x+7,y+237),f'{mode} / {v if mode!="bastion" else ("oblique" if v=="body" else "front")}',fill='#e0e8ed')
        sheet.save(sheets/f'faction_{faction}.png')
    (folder/'raster.json').write_text(json.dumps({'source_commit':r['source_commit'],'hashes':hashes,'differences':differences,'art_score':None},indent=2))
    print('PASS GUARD OPTICAL MATRIX RASTER: 50 actual frames, 8 sheets, 32 localized transitions, 16 exact restores')
if __name__=='__main__':audit(Path('build/qa/guard-optical-bastion-matrix'))
