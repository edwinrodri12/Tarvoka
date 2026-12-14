#!/usr/bin/env python3
"""Audit exported class/UID indexes and 2D roster atlas of the pinned M06 QA APK.
A known studio-only exclusion may remain in the global class cache; this is
not proof of runtime resolution. Atlas boundary contact is reported, not
misclassified as a confirmed clipping defect. No Godot execution is claimed.
"""
import argparse
import hashlib
import io
import json
import re
import struct
import zipfile
from pathlib import Path

from PIL import Image

ARCHIVE_SHA='6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6'
APK_SHA='7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643'
SOURCE='12089d35dac479dfd7ccda359397281dc0862682'
CACHE='assets/.godot/global_script_class_cache.cfg'
UID='assets/.godot/uid_cache.bin'
ATLAS='assets/assets/generated/tarvoka_units_32x4'
# Exact export_presets.cfg exclusions at SOURCE, not a general wildcard.
STUDIO=set('CombinedArtStudioWeb UnitArtStudioWeb BastionStudioAdapter Headquarters3D HeadquartersProductionV13 HeadquartersSpriteStudioV16 HeadquartersCityBatch3D HeadquartersEmblems3D HeadquartersFinish3D HeadquartersDetail3D HeadquartersHero4 HeadquartersArchitectureV7 HeadquartersFinishV8 HeadquartersReadabilityV9 HeadquartersSurfaceV10 HeadquartersRefinementV11 HeadquartersSilhouetteV12'.split())
BASES={'RefCounted','Control','PanelContainer','Node','VBoxContainer','Node3D','AcceptDialog'}
# UnitRoles.ORDER + ModernArsenal.ORDER; UnitSpriteAtlas.region at SOURCE.
ROLES='line scout bulwark piercer artillery assault engineer apc ifv tank spg mlrs mobile_aa sam ew logistics uav_recon fpv loitering ucav attack_heli transport_heli fighter bomber patrol missile_boat corvette frigate destroyer submarine landing_ship usv'.split()
POSES=['idle','move','attack','damaged']
UID_ALPHABET='abcdefghijklmnopqrstuvwxy012345678'
CLASS_ROW=re.compile(r'\{\s*"base": &"([A-Za-z0-9_]+)",\s*"class": &"([A-Za-z0-9_]+)",\s*"icon": "",\s*"language": &"GDScript",\s*"path": "(res://[^"\n]+\.gd)"\s*\}')


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def asset(path):
    need(path.startswith('res://') and all(x not in ('','.','..') for x in path[6:].split('/')) and '\\' not in path,'Noncanonical path: '+path)
    return 'assets/'+path[6:]


def unique_json(raw):
    def unique(pairs):
        result={}
        for key,val in pairs:
            need(key not in result,'Duplicate JSON key: '+key)
            result[key]=val
        return result
    return json.loads(raw,object_pairs_hook=unique)


def check_classes(read,names):
    s=read(CACHE).decode();prefix='list=Array[Dictionary]([';suffix='])\n'
    need(s.startswith(prefix) and s.endswith(suffix),'Class cache envelope')
    body=s[len(prefix):-len(suffix)];pos=0;rows=[]
    while pos<len(body):
        m=CLASS_ROW.match(body,pos);need(m is not None,'Invalid class record')
        rows.append(m.groups());pos=m.end()
        if pos==len(body):break
        need(body[pos:pos+2]==', ','Invalid class separator');pos+=2
    need(len(rows)==471,'Class inventory')
    need(len({x[1] for x in rows})==len({x[2] for x in rows})==len(rows),'Duplicate class identity or path')
    need(all(base in BASES for base,_,_ in rows),'Unexpected class base')
    excluded=set();resolved=[]
    for _,cls,path in rows:
        p=asset(path);stem=Path(p).stem
        if stem in STUDIO:
            need(p=='assets/scripts/ui/'+stem+'.gd','Unexpected excluded path')
            need(p not in names and p+'.remap' not in names and p[:-3]+'.gdc' not in names,'Studio code leaked: '+p)
            excluded.add(stem);continue
        need(p+'.remap' in names and p[:-3]+'.gdc' in names,'Unresolved gameplay class: '+cls)
        need(read(p[:-3]+'.gdc')[:4]==b'GDSC','Invalid compiled class: '+cls)
        remap=read(p+'.remap').decode().rstrip('\0')
        need(re.findall(r'^path="([^"\n]+)"$',remap,re.M)==[path[:-3]+'.gdc'],'Class remap mismatch: '+cls)
        resolved.append(cls)
    need(excluded==STUDIO and len(resolved)==454,'Class exclusion mismatch')
    return {'class_records':len(rows),'resolved_classes':len(resolved),'known_excluded_studio_classes':sorted(excluded),'runtime_lookup_proven':False}


def uid_number(s):
    need(s.startswith('uid://') and 0<len(s[6:])<=13,'Invalid UID text')
    value=0
    for c in s[6:]:
        need(c in UID_ALPHABET,'Invalid UID character');value=value*34+UID_ALPHABET.index(c)
    need(0<value<2**63,'UID outside signed range')
    return value


def check_uids(read,names):
    raw=read(UID);need(len(raw)>=4,'Truncated UID cache');count=struct.unpack_from('<I',raw)[0];pos=4;ids=set();paths=set()
    need(count==14,'UID count')
    for _ in range(count):
        need(pos+12<=len(raw),'Truncated UID record');uid,length=struct.unpack_from('<QI',raw,pos);pos+=12
        need(0<length<=1024 and pos+length<=len(raw),'Invalid UID path length');path=raw[pos:pos+length].decode();pos+=length
        need(uid not in ids and path not in paths,'Duplicate UID/path');ids.add(uid);paths.add(path)
        p=asset(path);need(p+'.import' in names,'UID import absent: '+p)
        remap=read(p+'.import').decode().rstrip('\0');u=re.findall(r'^uid="([^"\n]+)"$',remap,re.M);t=re.findall(r'^path="([^"\n]+)"$',remap,re.M)
        need(len(u)==len(t)==1 and uid_number(u[0])==uid,'UID disagrees with import: '+p)
        target=asset(t[0]);need(target in names and read(target)[:4]==b'GST2','UID target absent: '+p)
    need(pos==len(raw),'Trailing UID bytes')
    need({asset(p)+'.import' for p in paths}=={p for p in names if p.startswith('assets/') and p.endswith('.import')},'UID import coverage mismatch')
    return {'uid_records':count,'uid_import_matches':count}


def check_atlas(read,names):
    manifest=unique_json(read(ATLAS+'.json'));frames=manifest.pop('frames')
    need(manifest=={'atlas':'tarvoka_units_32x4.png','cell_px':96,'columns':8,'palette':'neutral grayscale; tinted using VisualStyle.faction_color()','poses':POSES,'schema':1,'size':[768,1536]},'Atlas metadata mismatch')
    expected={f'{role}/{pose}':[(i%8)*96,(i//8*4+j)*96,96,96] for i,role in enumerate(ROLES) for j,pose in enumerate(POSES)}
    need(frames==expected and all(type(v) is int for box in frames.values() for v in box),'Atlas roster/pose coordinates mismatch')
    remap=read(ATLAS+'.png.import').decode().rstrip('\0');targets=re.findall(r'^path="([^"\n]+)"$',remap,re.M);need(len(targets)==1,'Atlas remap ambiguity')
    target=asset(targets[0]);need(target in names,'Atlas texture missing');raw=read(target)
    need(len(raw)>68 and raw[:4]==b'GST2' and struct.unpack_from('<II',raw,8)==(768,1536),'Atlas texture header')
    payload=raw[56:];need(struct.unpack_from('<I',raw,52)[0]==len(payload),'Atlas texture payload length')
    with Image.open(io.BytesIO(payload)) as source:
        need(source.format=='WEBP' and source.size==(768,1536),'Atlas raster format');source.load();im=source.convert('RGBA')
    hashes=set();coverage=[];edges=[]
    for key,(x,y,w,h) in frames.items():
        f=im.crop((x,y,x+w,y+h));alpha=f.getchannel('A');hist=alpha.histogram();area=w*h-hist[0];bbox=alpha.getbbox();digest=sha(f.tobytes())
        need(0<area<w*h and bbox is not None,'Blank or opaque atlas frame: '+key)
        need(digest not in hashes,'Duplicate atlas frame: '+key);hashes.add(digest);coverage.append(area)
        if bbox[0]==0 or bbox[1]==0 or bbox[2]==w or bbox[3]==h:edges.append(key)
    return {'roster_roles':len(ROLES),'poses_per_role':len(POSES),'distinct_nonempty_frames':len(hashes),'min_nontransparent_pixels':min(coverage),'max_nontransparent_pixels':max(coverage),'frames_touching_cell_boundary':sorted(edges),'atlas_rgba_sha256':sha(im.tobytes()),'visual_clipping_certified':False}


def audit(path,negative=False):
    raw=Path(path).read_bytes();need(sha(raw)==ARCHIVE_SHA,'Wrong archive')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist()))==7 and z.testzip() is None,'Outer ZIP integrity')
        need(z.read('source_commit.txt').decode().strip()==SOURCE,'Source mismatch');apk=z.read('TARVOKA-playable-emulator-qa.apk');need(sha(apk)==APK_SHA,'Wrong APK')
    with zipfile.ZipFile(io.BytesIO(apk)) as z:
        names=set(z.namelist());need(len(names)==len(z.namelist())==1421 and z.testzip() is None,'APK ZIP integrity')
        result={**check_classes(z.read,names),**check_uids(z.read,names),**check_atlas(z.read,names),'production_approved':False}
        if negative:
            manifest=unique_json(z.read(ATLAS+'.json'));manifest['frames']['line/idle']=manifest['frames']['line/move']
            altered=json.dumps(manifest).encode();cache=z.read(CACHE);uids=z.read(UID)
            test_cases=[
                ('missing playable class',check_classes,None,None,names-{'assets/scripts/ui/UnitSpriteAtlas.gdc'}),
                ('studio code reintroduced',check_classes,None,None,names|{'assets/scripts/ui/UnitArtStudioWeb.gdc'}),
                ('duplicate class name',check_classes,CACHE,cache.replace(b'TarvokaA01ReconAirframeV11',b'TarvokaA01ReconAirfoilV4',1),names),
                ('UID numeric mismatch',check_uids,UID,uids[:4]+bytes([uids[4]^1])+uids[5:],names),
                ('UID trailing byte',check_uids,UID,uids+b'x',names),
                ('wrong pose mapping',check_atlas,ATLAS+'.json',altered,names),
                ('duplicate JSON key',check_atlas,ATLAS+'.json',z.read(ATLAS+'.json').replace(b'"schema": 1',b'"schema": 1, "schema": 1',1),names),
            ]
            target=next(n for n in names if n.endswith('.ctex') and 'tarvoka_units_32x4' in n);tex=z.read(target)
            with Image.open(io.BytesIO(tex[56:])) as im:
                im=im.convert('RGBA');im.paste((0,0,0,0),(0,0,96,96));buf=io.BytesIO();im.save(buf,format='WEBP',lossless=True);payload=buf.getvalue()
            test_cases.append(('blank frame',check_atlas,target,tex[:52]+struct.pack('<I',len(payload))+payload,names))
            result['negative_tests']=[]
            for label,fn,key,replacement,inventory in test_cases:
                need(key is None or replacement!=z.read(key),'Unchanged mutation: '+label)
                try:fn(lambda n:replacement if n==key else z.read(n),inventory)
                except ValueError as e:result['negative_tests'].append({'case':label,'reason':str(e)})
                else:raise AssertionError('Accepted mutation: '+label)
    return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive');p.add_argument('--negative-tests',action='store_true');a=p.parse_args();print(json.dumps(audit(a.archive,a.negative_tests),indent=2))
