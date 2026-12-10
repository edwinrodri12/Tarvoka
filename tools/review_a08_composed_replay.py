"""Audit exact all-unit Pages package and signed A08 replay, independently of its build."""
import argparse
import re
import json
from pathlib import Path
from zipfile import ZipFile
from review_a08_pck import inspect_pack, SIX_MODE_EXTRA
from review_a08_ventral_webgl_archive import Archive, LAYOUTS, need, sha, diff_max, verify_report as ventral
from review_a08_nine_mode_archive import verify_report as nine
from review_a08_ten_mode_archive import verify_report as ten
from review_a08_eleven_mode_archive import PINS, verify_report as eleven
from PIL import Image,ImageDraw,ImageChops

SIGNED={
 'studio-version.json','check-a08.cjs','check-ventral.cjs','ventral/receipt.json',
 'check_a08_shared_webgl.cjs','check_a08_ventral_webgl.cjs','layered-pck.json',
 'check_a08_nine_mode_webgl.cjs','nine/receipt.json','check_a08_ten_mode_webgl.cjs',
 'ten/receipt.json','check_a08_eleven_mode_webgl.cjs','eleven/receipt.json'}
HELPERS={
 'check-a08.cjs':'check_a08_shared_webgl.cjs',
 'check-ventral.cjs':'check_a08_ventral_webgl.cjs',
 **{f'check_a08_{n}_mode_webgl.cjs':f'check_a08_{n}_mode_webgl.cjs' for n in ('nine','ten','eleven')},
 'check_a08_shared_webgl.cjs':'check_a08_shared_webgl.cjs',
 'check_a08_ventral_webgl.cjs':'check_a08_ventral_webgl.cjs'}
SOURCE_PINS={**PINS,'a08_source_sha256':'A08BomberV1',
 'a08_finish_source_sha256':'A08InspectionFinishV110',
 'a08_exhaust_source_sha256':'A08ExhaustInspectionReview',
 'a08_neutral_source_sha256':'A08NeutralPanelFinishReview',
 'a08_wing_seated_source_sha256':'A08SeatedWingJoinReview',
 'a08_wing_source_sha256':'A08WingJoinFinishReview'}
MODES={'ventral':(ventral,('wing','ventral','restored'),6),
       'nine':(nine,('ventral','relief','aft','restored'),8),
       'ten':(ten,('aft','skin','restored'),6),
       'eleven':(eleven,('skin','dorsal','restored'),6)}

class ExactRoot(Archive):
    # The all-unit export legitimately includes other embedded index.pck
    # files. Resolve the exact served root; never match by basename/suffix.
    def get(self,name,limit):
        need(name in self.names,'missing exact archive member '+name)
        entry=self.names[name]
        need(0<entry.file_size<=limit,'invalid member size '+name)
        return self.z.read(entry)

class Replay(ExactRoot):
    def get(self,suffix,limit):
        return super().get(suffix.removeprefix('a08-browser/'),limit)

def verify_signature(archive,expected):
    sums=archive.get('SHA256SUMS',65536)
    need(sha(sums)==expected,'signed replay digest differs')
    records={}
    for line in sums.decode('ascii').splitlines():
        match=re.fullmatch(r'([a-f0-9]{64})  ([A-Za-z0-9_./-]+)',line)
        need(match is not None,'invalid signed inventory entry')
        digest,name=match.groups()
        need(name in SIGNED and name not in records,'unexpected or duplicate signed member')
        records[name]=digest
    need(set(records)==SIGNED,'incomplete signed replay inventory')
    for name,digest in records.items():
        need(sha(archive.get(name,8*1024*1024))==digest,'signed member differs '+name)
    return records

def verify_full_frame(archive,mode,report,frames):
    alias=report['alias'];w,h,_=LAYOUTS[alias]
    images=[archive.png(f'{mode}/{alias}-{x}.png',(w,h))[0] for x in frames]
    need(diff_max(images[0],images[-1]).getextrema()==(0,0),'nonexact full-frame restore')
    local=[report['locality']] if mode=='ventral' else [t['locality'] for t in report['transitions']]
    need(len(local)==len(images)-2,'wrong transition count')
    for before,after,loc in zip(images,images[1:],local):
        mask=Image.new('L',(w,h));draw=ImageDraw.Draw(mask)
        for p in loc['parts']:
            x,y,X,Y=p['rect']
            need(0<=x<X<=w and 0<=y<Y<=h,'invalid part bounds')
            draw.rectangle((x,y,X-1,Y-1),fill=255)
        delta=diff_max(before,after).point(lambda v:255 if v>6 else 0)
        need(ImageChops.subtract(delta,mask).getbbox() is None,'nonlocal full-frame changes')
    return len(local)

def audit(package,replay,source,source_dir,expected_replay):
    need(re.fullmatch('[a-f0-9]{40}',source) and re.fullmatch('[a-f0-9]{64}',expected_replay),'invalid independent pin')
    pins={k:sha((source_dir/'scripts/ui'/f'{stem}.gd').read_bytes()) for k,stem in SOURCE_PINS.items()}
    with ZipFile(package) as zp,ZipFile(replay) as ze:
        p,e=ExactRoot(zp),Replay(ze)
        signatures=verify_signature(e,expected_replay)
        for alias,name in HELPERS.items():
            need(signatures[alias]==sha((source_dir/'tools'/name).read_bytes()),'helper differs from reviewed source '+alias)
        raw=p.get('studio-version.json',65536)
        need(raw==e.get('studio-version.json',65536),'replay manifest differs')
        manifest=p.json('studio-version.json');pack=p.get('index.pck',128*1024*1024);digest=sha(pack)
        need(manifest['source_commit']==source and manifest['bundle_sha256']==digest and
             all(manifest.get(k)==v for k,v in pins.items()) and
             all(manifest.get('a08_'+k+'_review')==k+'-v1' for k in
                 ('wing','ventral','relief','aft','skin','dorsal')) and
             'a08_satin_review' not in manifest,'wrong independent source identity')
        compiled=inspect_pack(pack,True,(*SIX_MODE_EXTRA,*PINS.values()))
        need(len(compiled['resources'])==26 and e.json('layered-pck.json')==
             dict(source_commit=source,bundle_sha256=digest,**compiled),'compiled proof mismatch')
        results={};count=0
        for mode,(verify,frames,transfers) in MODES.items():
            receipt=e.json(f'{mode}/receipt.json')
            need(receipt['manifest']==receipt['served']==manifest and
                 receipt['direct']==dict(sha256=digest,bytes=len(pack)),'served package mismatch')
            reports=receipt['reports']
            need(len(reports)==2 and {r['alias'] for r in reports}==set(LAYOUTS),'missing layout')
            need(sum(len(r['transfers']) for r in reports)==transfers,'wrong group transfer count')
            results[mode]=[verify(r,digest,len(pack),source,e) for r in reports]
            for r in reports:verify_full_frame(e,mode,r,frames)
            count+=transfers
        return dict(source_commit=source,bundle_sha256=digest,bytes=len(pack),source_pins=pins,
            replay_sha256=expected_replay,signed_members=signatures,compiled=compiled,transfers=count,groups=results)

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--package',required=True,type=Path);p.add_argument('--replay',required=True,type=Path)
    p.add_argument('--source',required=True);p.add_argument('--source-dir',required=True,type=Path)
    p.add_argument('--replay-sha256',required=True);p.add_argument('--out',required=True,type=Path)
    a=p.parse_args();r=audit(a.package,a.replay,a.source,a.source_dir,a.replay_sha256)
    a.out.write_text(json.dumps(r,indent=2)+'\n')
    print('PASS A08 INDEPENDENT COMPOSED REPLAY',r['transfers'],len(r['signed_members']),len(r['compiled']['resources']))
