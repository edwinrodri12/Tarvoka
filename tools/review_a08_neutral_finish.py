"""Independent auditor for the six native A08 material comparison frames.

The source commit and source-file hashes must be supplied by the caller from
the tested Git commit, not inferred from the artifact's own claims.
"""
import argparse
import hashlib
import io
import json
import re
import stat
import zipfile
from pathlib import Path, PurePosixPath
from PIL import Image, ImageChops, ImageFilter

SIZE=(900,650)
SOURCES={
    'scripts/ui/A08NeutralPanelFinishReview.gd',
    'scripts/ui/A08BomberV1.gd',
    'scripts/ui/A08InspectionFinishV110.gd',
    'scripts/ui/A08ExhaustInspectionReview.gd',
    'tests/test_a08_neutral_panel_finish.gd',
}
NAMES={f'{kind}_{i}.png' for kind in ('exhaust','finish') for i in range(3)}
REQUIRED=NAMES|{'receipt.json','raster.json','source.sha256','native.log'}
HEX=re.compile(r'^[a-f0-9]{64}$')


def need(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def hash_list(data):
    result={}
    for line in data.decode('utf-8').splitlines():
        match=re.fullmatch(r'([a-f0-9]{64})  ([a-zA-Z0-9_./-]+)',line)
        need(match is not None,'Malformed source hash line')
        value,path=match.groups()
        need(path not in result,'Duplicate source hash')
        result[path]=value
    need(set(result)==SOURCES,'Wrong source file set')
    return result


def archive(path):
    found={}
    with zipfile.ZipFile(path) as z:
        need(len(z.infolist())<=32,'Too many archive members')
        need(sum(m.file_size for m in z.infolist())<=64*1024*1024,'Oversized archive')
        for m in z.infolist():
            p=PurePosixPath(m.filename)
            need(not p.is_absolute() and '..' not in p.parts and '\\' not in m.filename,'Unsafe archive path')
            need(not stat.S_ISLNK(m.external_attr>>16),'Symbolic link')
            if m.is_dir():
                continue
            if p.name in REQUIRED:
                need(p.name not in found,'Duplicate archive member')
                need(m.file_size<=12*1024*1024,'Oversized member')
                found[p.name]=z.read(m)
        need(z.testzip() is None,'Archive CRC mismatch')
    need(set(found)==REQUIRED,'Incomplete evidence archive')
    return found


def image(data):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format=='PNG' and im.size==SIZE,'Wrong PNG format or size')
        rgba=im.convert('RGBA')
        need(rgba.getchannel('A').getextrema()==(255,255),'Nonopaque frame')
        rgb=rgba.convert('RGB')
        need(len(rgb.resize((180,130)).quantize(colors=64).getcolors())>=16,'Blank/low-detail frame')
        return rgb


def maximum(a,b):
    r,g,b=ImageChops.difference(a,b).split()
    return ImageChops.lighter(ImageChops.lighter(r,g),b)


def pixels(mask):
    return mask.histogram()[255]


def foreground(im,bg):
    return maximum(im,Image.new('RGB',im.size,bg)).point(lambda x:255 if x>12 else 0)


def compare(a,b):
    corners=[(0,0),(SIZE[0]-1,0),(0,SIZE[1]-1),(SIZE[0]-1,SIZE[1]-1)]
    bg=a.getpixel(corners[0])
    need(all(im.getpixel(p)==bg for im in (a,b) for p in corners),'Background/camera mismatch')
    fa,fb=foreground(a,bg),foreground(b,bg)
    union=ImageChops.lighter(fa,fb)
    intersection=ImageChops.darker(fa,fb)
    area=pixels(union)
    need(area>=10000,'Model too small')
    # Texture values can cross the background threshold at thin edges.
    # Allow a two-pixel halo, not a displaced or resized aircraft.
    lost=ImageChops.subtract(fa,fb.filter(ImageFilter.MaxFilter(5)))
    gained=ImageChops.subtract(fb,fa.filter(ImageFilter.MaxFilter(5)))
    silhouette=pixels(lost)+pixels(gained)
    need(silhouette<=max(20,round(area*.005)),'Unexpected silhouette change')
    need(pixels(intersection)/area>=.97,'Weak foreground overlap')
    delta=maximum(a,b)
    strong=delta.point(lambda x:255 if x>6 else 0)
    changed=pixels(strong)
    outside=pixels(ImageChops.subtract(strong,union.filter(ImageFilter.MaxFilter(5))))
    need(outside==0,'Changed pixels outside model')
    need(changed>=500,'Insufficient visible material difference')
    need(changed<=area*1.03,'Unexpected full-frame change')
    return {'foreground_pixels':area,'silhouette_difference':silhouette,
            'foreground_overlap':pixels(intersection)/area,
            'outside_model':outside,'rgb_gt6':changed,
            'rgb_gt18':sum(delta.histogram()[19:]),
            'changed_bbox':strong.getbbox()}


def audit(path,source,expected):
    need(re.fullmatch(r'[a-f0-9]{40}',source) is not None,'Invalid expected commit')
    need(set(expected)==SOURCES and all(HEX.fullmatch(x) for x in expected.values()),'Invalid independent source hashes')
    data=archive(path)
    need(hash_list(data['source.sha256'])==expected,'Source digest mismatch')
    receipt=json.loads(data['receipt.json'])
    raster=json.loads(data['raster.json'])
    need(receipt.get('source_commit')==raster.get('source_commit')==source,'Wrong source commit')
    need(receipt.get('pairs')==675 and receipt.get('failures')==0,'Native test did not pass')
    budgets=receipt.get('budgets',{})
    need(set(budgets)=={'6','8','13'} and budgets['6']==budgets['8']==[0,0],'Tactical texture regression')
    need(isinstance(budgets['13'],list) and len(budgets['13'])==2 and all(type(n) is int and n>0 for n in budgets['13']),'Missing inspection resource budget')
    log=data['native.log'].decode('utf-8')
    need('PASS A08 NEUTRAL PANEL FINISH: 27 variants, 675 action pairs, unchanged geometry and texture budget, six native frames' in log,'Missing native success marker')
    need(not any(x in log for x in ('SCRIPT ERROR:','Parse Error:','Assertion failed','ERROR:')),'Native error in log')
    hashes={name:digest(data[name]) for name in NAMES}
    need(raster.get('sha256')==hashes,'Raster SHA256 mismatch')
    images={name:image(data[name]) for name in NAMES}
    results={}
    for i in range(3):
        result=compare(images[f'exhaust_{i}.png'],images[f'finish_{i}.png'])
        claimed=raster.get('differences',{}).get(str(i),{})
        need(all(claimed.get(k)==result[k] for k in ('rgb_gt6','rgb_gt18')),'Raster count mismatch')
        results[str(i)]=result
    return {'source_commit':source,'source_sha256':expected,
            'archive_sha256':digest(Path(path).read_bytes()),
            'frame_sha256':hashes,'native_pairs':675,'texture_budgets':budgets,
            'views':results,'status':'PASS_NATIVE_MATERIAL_EVIDENCE'}


def main():
    p=argparse.ArgumentParser()
    p.add_argument('archive',type=Path)
    p.add_argument('--source',required=True)
    p.add_argument('--source-hashes',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path)
    args=p.parse_args()
    result=audit(args.archive,args.source,hash_list(args.source_hashes.read_bytes()))
    args.out.parent.mkdir(parents=True,exist_ok=True)
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result))


if __name__=='__main__':
    main()
