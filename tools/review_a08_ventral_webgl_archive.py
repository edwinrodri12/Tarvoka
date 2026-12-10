"""Independently re-audit archived seven-mode browser evidence and compiled PCK.

Requires the reviewed commit and ventral source digest as independent inputs.
Never executes downloaded files, extracts ZIP paths, or claims Android proof.
"""
import argparse
import hashlib
import io
import json
import math
import re
from pathlib import Path, PurePosixPath
from urllib.parse import urlparse
from zipfile import ZipFile

from PIL import Image, ImageChops
from review_a08_pck import inspect_pack, SIX_MODE_EXTRA, json_unique

PARTS = {'Airframe/Fuselage/ReviewVentral'+suffix
         for suffix in ('ForwardL','ForwardR','AftL','AftR')}
LAYOUTS = {'a08': (1280,720,'mouse'), 'bombardero': (844,390,'touch')}
ACTIONS = ['a08_attack','damage_4','damage_0','a08_lod6','a08_lod8','a08_lod13']


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


class Archive:
    def __init__(self, z):
        self.z=z
        entries=z.infolist()
        need(len(entries)<=2000 and sum(e.file_size for e in entries)<=512*1024*1024,
             'oversized archive')
        self.names={}
        for entry in entries:
            path=PurePosixPath(entry.filename)
            need(not path.is_absolute() and '..' not in path.parts and '\\' not in entry.filename,
                 'unsafe path')
            if entry.is_dir():
                continue
            need(entry.filename not in self.names,'duplicate member')
            self.names[entry.filename]=entry
        need(z.testzip() is None,'bad archive CRC')

    def get(self,suffix,limit):
        paths=[p for p in self.names if p==suffix or p.endswith('/'+suffix)]
        need(len(paths)==1,'missing or ambiguous member '+suffix)
        entry=self.names[paths[0]]
        need(0<entry.file_size<=limit,'invalid member size '+suffix)
        return self.z.read(entry)

    def json(self,suffix):
        return json_unique(self.get(suffix,4*1024*1024))

    def png(self,suffix,size):
        raw=self.get(suffix,8*1024*1024)
        with Image.open(io.BytesIO(raw)) as im:
            need(im.format=='PNG' and im.size==size and im.mode in ('RGB','RGBA'),'invalid PNG '+suffix)
            if im.mode=='RGBA':
                need(im.getchannel('A').getextrema()==(255,255),'nonopaque screenshot')
            return im.convert('RGB'),sha(raw)


def rect(value,size):
    need(isinstance(value,list) and len(value)==4 and all(type(n) is int for n in value),'bad rectangle')
    x,y,X,Y=value
    need(0<=x<X<=size[0] and 0<=y<Y<=size[1],'rectangle out of bounds')
    return tuple(value)


def diff_max(a,b):
    r,g,b=ImageChops.difference(a,b).split()
    return ImageChops.lighter(ImageChops.lighter(r,g),b)


def recheck_raster(before,after,restored,receipt,expected_parts=PARTS):
    size=before.size
    need(after.size==restored.size==size,'dimension mismatch')
    region=rect(receipt['region'],size)
    x,y,X,Y=region
    need(X-x>=100 and Y-y>=100,'small viewport')
    items=receipt['parts']
    need(len(items)==len(expected_parts) and {p['path'] for p in items}==expected_parts,'wrong fitting inventory')
    boxes=[rect(p['rect'],size) for p in items]
    need(all(max(x,b[0])<min(X,b[2]) and max(y,b[1])<min(Y,b[3]) for b in boxes),'fitting outside viewport')
    delta=diff_max(before,after)
    pixels=delta.load()
    counts=[0]*len(items)
    inside=outside=maximum=0
    for yy in range(y,Y):
        for xx in range(x,X):
            d=pixels[xx,yy]
            if d<=6:continue
            hits=[i for i,(a,b,c,e) in enumerate(boxes) if a<=xx<c and b<=yy<e]
            if hits:
                inside+=1
                for i in hits:counts[i]+=1
            else:
                outside+=1
                maximum=max(maximum,d)
    colors=[len(set(im.crop(region).getdata())) for im in (before,after)]
    need(inside>=12 and outside<=max(12,math.ceil(inside*.05)) and min(colors)>=32,'nonlocal or invisible change')
    need((inside,outside,maximum,*colors)==tuple(receipt[k] for k in
         ('inside','outside','maxOutside','colorsBefore','colorsAfter')),'raster count mismatch')
    need(counts==[p['changed'] for p in items],'per-part pixel mismatch')
    restored_delta=diff_max(before,restored).crop(region)
    maximum=restored_delta.getextrema()[1]
    need(maximum<=6,'restoration differs')
    return dict(inside=inside,outside=outside,restored=dict(changed=0,max=maximum))


def verify_transfer(t,digest,byte_count,source):
    need(t['sha256']==digest and t['bytes']==byte_count,'transfer package differs')
    u=urlparse(t['url'])
    need(u.scheme in ('http','https') and u.path.endswith('/index.pck') and u.query in ('','rev='+source),
         'unexpected transfer URL')


def verify_report(report,digest,byte_count,source,archive):
    alias=report['alias']
    width,height,input_kind=LAYOUTS[alias]
    need((report['width'],report['height'])==(width,height),'incorrect layout')
    prior,info,restored=(report[k] for k in ('prior','info','restored'))
    for data,mode,meshes,tris in [(prior,'wing',116,4988),(info,'ventral',120,5116),(restored,'wing',116,4988)]:
        need(data['role']=='bomber' and data['same_selector'] is True and data['review']==mode and
             data['review_active'] is True and data['focus']=='bottom' and data['lod']==13 and
             data['stage']==0 and data['visible_meshes']==meshes and data['triangles']==tris and
             data['transparent']==0,'wrong native actor')
    need('ventral_fittings' not in prior and 'ventral_fittings' not in restored,'layer leaked')
    proof=info['ventral_fittings']
    need(proof['triangles']==128 and proof['materials']==1 and proof['new_materials']==0 and
         proof['new_textures']==0 and len(proof['parts'])==4 and
         {p['path'] for p in proof['parts']}==PARTS,'wrong ventral resource proof')
    need(all(p['visible'] is True and p['triangles']==32 and p['uv_count']==96
             for p in proof['parts']),'bad plate')
    runtime=report['runtime']
    need(len(runtime)==3 and all(type(x['draws']) is int and x['draws']>=32 and
         type(x['delta']) is int and x['delta']>=16 and x['contexts']>=1 and x['lost']==0 for x in runtime),
         'invalid draw evidence')
    transfers=report['transfers']
    need(len(transfers)==3,'missing PCK transfer')
    for t in transfers:verify_transfer(t,digest,byte_count,source)
    native=report['native']
    need(native['input']==input_kind and [x['key'] for x in native['trace']]==ACTIONS and
         all(x['after']==x['before']+1 for x in native['trace']),'invalid native input trace')
    need(native['attack']['peak_bay_angle']>0.5 and native['attack']['action']=='a08_attack','missing bay action')
    wreck,repair=native['wreck'],native['repaired']
    need(wreck['actor']==repair['actor'] and wreck['stage']==4 and repair['stage']==0 and
         wreck['wing_visible']==5 and repair['wing_visible']==6,'damage/repair evidence differs')
    need(all(s['ventral_active'] is True and s['ventral_requested'] is True and s['ventral_visible']==4
             for s in (wreck,repair)),'ventral damage state differs')
    lods=native['lods']
    need([x['lod'] for x in lods]==[6,8,13] and len({repair['actor'],*(x['actor'] for x in lods)})==4,'wrong LOD lifecycle')
    for state in lods:
        active=state['lod']==13
        need(state['stage']==0 and state['ventral_requested'] is True and state['ventral_active'] is active and
             state['ventral_visible']==(4 if active else 0),'wrong tactical suspension')
    images,hashes=[],{}
    for mode in ('wing','ventral','restored'):
        suffix=f'a08-browser/ventral/{alias}-{mode}.png'
        im,h=archive.png(suffix,(width,height))
        images.append(im);hashes[mode]=h
    raster=recheck_raster(*images,report['locality'])
    need(raster['restored']==report['restoration'],'restoration receipt mismatch')
    return dict(alias=alias,sha256=hashes,**raster)


def audit(package,evidence,source,ventral_digest):
    need(re.fullmatch('[a-f0-9]{40}',source) and re.fullmatch('[a-f0-9]{64}',ventral_digest),'invalid independent pin')
    with ZipFile(package) as zp, ZipFile(evidence) as ze:
        p,e=Archive(zp),Archive(ze)
        manifest=p.json('studio-version.json')
        pack=p.get('index.pck',128*1024*1024)
        digest=sha(pack)
        need(manifest['source_commit']==source and manifest['a08_ventral_source_sha256']==ventral_digest and
             manifest['bundle_sha256']==digest and manifest['a08_ventral_review']=='ventral-v1' and
             manifest['a08_wing_review']=='wing-v1','manifest does not match independent pin')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,'A08VentralServiceReview'))
        native=e.json('a08-focal-export/pck.json')
        need(native==dict(source_commit=source,bundle_sha256=digest,**compiled),'compiled package receipt mismatch')
        receipt=e.json('a08-browser/ventral/receipt.json')
        need(receipt['manifest']==receipt['served']==manifest and
             receipt['direct']==dict(sha256=digest,bytes=len(pack)),'browser package identity differs')
        reports=receipt['reports']
        need(len(reports)==2 and {r['alias'] for r in reports}==set(LAYOUTS),'missing desktop/mobile')
        checked=[verify_report(r,digest,len(pack),source,e) for r in reports]
        return dict(source_commit=source,bundle_sha256=digest,ventral_source_sha256=ventral_digest,
                    bytes=len(pack),compiled=compiled,layouts=checked,transfers=6)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--package',required=True,type=Path)
    parser.add_argument('--evidence',required=True,type=Path)
    parser.add_argument('--source',required=True)
    parser.add_argument('--ventral-digest',required=True)
    parser.add_argument('--out',required=True,type=Path)
    args=parser.parse_args()
    result=audit(args.package,args.evidence,args.source,args.ventral_digest)
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS A08 INDEPENDENT ARCHIVE AUDIT',json.dumps(result))
