#!/usr/bin/env python3
"""Check the exported resource index of one immutable QA APK, without Godot.
Checks package references and headers, not GDScript execution or scene loading.
"""
import argparse
import hashlib
import io
import json
import re
import struct
import zipfile
from pathlib import Path, PurePosixPath

ARCHIVE_SHA = '6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6'
APK_SHA = '7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643'
SOURCE = '12089d35dac479dfd7ccda359397281dc0862682'
TREE = 'cc698a9f216222c613ca6cb9d3bf7f634ea9dcd0'
ICON = 'res://assets/branding/tarvoka_emblem_fictional_planet_512.webp'
FALLBACK = 'res://assets/branding/tarvoka_icon_fictional_planet_64.png'
REQUIRED_UI = ('Main','HomeMenu','CommandMenu','MenuSafeLayout','MobileSafeRect','EmbeddedDialogSafeLayout','OverlaySafeLayout','ImmersiveBattleHud','InspectionCardLayout','ObjectivesRadarPanel','ResultsPanel','ArsenalHomeScreen','CreditsHomeScreen','FactionSelection','SavedMatchesMenu','SettingsHomeScreen','SkirmishSetup','StoryChapterMenu')


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def asset(path):
    need(path.startswith('res://'), 'Non-resource path: '+path)
    tail=path[6:]
    need(bool(tail) and not tail.startswith('/') and '\\' not in tail and all(x not in ('','.','..') for x in tail.split('/')), 'Noncanonical resource path: '+path)
    return 'assets/'+tail


def project_strings(raw):
    need(raw[:4]==b'ECFG' and len(raw)>=8,'Invalid project header')
    pos=8; count=struct.unpack_from('<I',raw,4)[0]; result={}; seen=set()
    def take():
        nonlocal pos
        need(pos+4<=len(raw),'Truncated project')
        length=struct.unpack_from('<I',raw,pos)[0];pos+=4
        need(pos+length<=len(raw),'Truncated project field')
        out=raw[pos:pos+length];pos+=length;return out
    for _ in range(count):
        key=take().decode(); value=take()
        need(key not in seen,'Duplicate project key');seen.add(key)
        if len(value)>=8 and value[:4]==b'\x04\0\0\0':
            length=struct.unpack_from('<I',value,4)[0]
            need(len(value)==8+(length+3)//4*4 and not any(value[8+length:]),'Bad string variant')
            result[key]=value[8:8+length].decode()
    need(pos==len(raw),'Trailing project bytes')
    return result


def audit_resources(read, names):
    names=set(names); targets={}; counts={'gdc':0,'scn':0,'ctex':0}; sizes={}
    for name in sorted(names):
        if not name.startswith('assets/') or not name.endswith(('.remap','.import')):
            continue
        raw=read(name).decode().rstrip('\0'); need(raw.startswith('[remap]\n'),'Invalid remap header: '+name)
        paths=re.findall(r'^path(?:\.[a-z0-9_]+)?="([^"\n]+)"$',raw,re.M)
        need(len(paths)==1,'Missing or ambiguous path: '+name)
        target=asset(paths[0]); kind=target.rsplit('.',1)[-1]
        source=name.rsplit('.',1)[0]
        expected='gdc' if source.endswith('.gd') else 'scn' if source.endswith('.tscn') else 'ctex' if name.endswith('.import') else ''
        need(kind==expected and kind in counts,'Wrong remap type: '+name)
        need(target in names and target not in targets.values(),'Missing or shared target: '+target)
        data=read(target); magic={'gdc':b'GDSC','scn':b'RSRC','ctex':b'GST2'}[kind]
        need(data[:4]==magic and len(data)>16,'Wrong resource header: '+target)
        if kind=='gdc':need(target==source[:-3]+'.gdc','Script remap points to another script: '+name)
        if kind=='scn':need(target.endswith('-'+PurePosixPath(source).stem+'.scn'),'Scene remap points to another scene: '+name)
        if kind=='ctex':
            need(re.fullmatch(re.escape(PurePosixPath(source).name)+r'-[0-9a-f]{32}\.ctex',PurePosixPath(target).name) is not None,'Texture remap identity mismatch: '+name)
            w,h=struct.unpack_from('<II',data,8);need(0<w<=8192 and 0<h<=8192,'Invalid texture dimensions');sizes[source]=(w,h)
        targets[name]=target; counts[kind]+=1
    need(counts=={'gdc':588,'scn':52,'ctex':14},'Resource index inventory mismatch')
    compiled={n for n in names if n.startswith('assets/') and n.endswith(('.gdc','.scn','.ctex'))}
    need(compiled==set(targets.values()),'Orphan compiled resource')
    for ui in REQUIRED_UI:need('assets/scripts/ui/'+ui+'.gd.remap' in targets,'Missing interface script '+ui)
    for i in range(1,51):need(f'assets/scenes/CampaignChapter{i:02d}.tscn.remap' in targets,'Missing campaign chapter '+str(i))
    project=project_strings(read('assets/project.binary'))
    need(project.get('application/run/main_scene')=='res://scenes/Main.tscn' and asset(project['application/run/main_scene'])+'.remap' in targets,'Wrong entry scene')
    need(project.get('application/config/icon')==ICON,'Wrong configured emblem')
    need(project.get('application/config/name')=='TARVOKA','Wrong game name')
    need(sizes.get(asset(ICON))==(512,512) and sizes.get(asset(FALLBACK))==(64,64),'Wrong emblem dimensions')
    need(asset(ICON) in names,'Missing raw emblem');webp=read(asset(ICON));need(webp[:4]==b'RIFF' and webp[8:12]==b'WEBP' and struct.unpack_from('<I',webp,4)[0]+8==len(webp),'Invalid raw emblem container')
    return {'remaps':len(targets),'compiled_resources':counts,'campaign_scene_remaps':50,'interface_script_remaps':len(REQUIRED_UI),'texture_dimensions':{k:list(v) for k,v in sizes.items()},'raw_emblem_sha256':sha(webp),'main_scene':project['application/run/main_scene'],'runtime_certified':False,'production_approved':False}


def audit_textures(read, names):
    """Decode the exact single-image WebP CTEX layout used by this build."""
    from PIL import Image
    names=set(names); results={}; decoded={}
    for name in sorted(names):
        if not name.startswith('assets/') or not name.endswith('.ctex'):
            continue
        raw=read(name)
        need(len(raw)>68 and raw[:4]==b'GST2' and struct.unpack_from('<I',raw,4)[0]==1,'Invalid CTEX header: '+name)
        width,height=struct.unpack_from('<II',raw,8)
        need(0<width<=8192 and 0<height<=8192,'Invalid CTEX dimensions: '+name)
        inner_width,inner_height=struct.unpack_from('<HH',raw,40)
        need((inner_width,inner_height)==(width,height),'CTEX inner dimensions mismatch: '+name)
        payload=raw[56:]
        need(struct.unpack_from('<I',raw,52)[0]==len(payload) and payload[:4]==b'RIFF' and payload[8:12]==b'WEBP' and struct.unpack_from('<I',payload,4)[0]+8==len(payload),'CTEX payload length or format: '+name)
        with Image.open(io.BytesIO(payload)) as im:
            need(im.format=='WEBP' and im.size==(width,height),'CTEX raster dimensions mismatch: '+name)
            im.load(); pixels=im.convert('RGBA').tobytes()
            need(any(pixels[3::4]),'Fully transparent CTEX: '+name)
            results[name]={'size':[width,height],'mode':im.mode,'rgba_sha256':sha(pixels)}
            decoded[name]=pixels
    need(len(results)==14,'Texture decode inventory mismatch')
    emblem_names=[n for n in results if PurePosixPath(n).name.startswith(PurePosixPath(asset(ICON)).name+'-')]
    need(len(emblem_names)==1 and asset(ICON) in names,'Missing emblem comparison pair')
    with Image.open(io.BytesIO(read(asset(ICON)))) as im:
        need(im.format=='WEBP' and im.size==(512,512),'Raw emblem format or dimensions')
        im.load();need(im.convert('RGBA').tobytes()==decoded[emblem_names[0]],'Emblem pixel mismatch')
    return {'decoded_textures':len(results),'textures':results,'emblem_rgba_identical':True}


def audit(path,negative=False,decode=False):
    raw=Path(path).read_bytes();need(sha(raw)==ARCHIVE_SHA,'Archive SHA mismatch')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist()))==7 and z.testzip() is None,'Outer archive inventory or CRC')
        need(z.read('source_commit.txt').decode().strip()==SOURCE and z.read('source_tree.txt').decode().strip()==TREE,'Wrong source identity')
        apk=z.read('TARVOKA-playable-emulator-qa.apk');need(sha(apk)==APK_SHA,'APK SHA mismatch')
    with zipfile.ZipFile(io.BytesIO(apk)) as a:
        names=a.namelist();need(len(names)==len(set(names))==1421 and a.testzip() is None,'APK inventory or CRC')
        receipt=audit_resources(a.read,names)
        if decode:receipt.update(audit_textures(a.read,names))
        if negative:
            emblem=asset(ICON)+'.import'; target=asset(ICON); main='assets/scripts/ui/Main.gd.remap'; scene='assets/scenes/CampaignChapter01.tscn.remap'
            tests=[('missing resource',None,None,[n for n in names if n!=target]),('missing chapter',None,None,[n for n in names if n!=scene]),('wrong script',main,a.read(main).replace(b'Main.gdc',b'HomeMenu.gdc'),names),('path traversal',main,a.read(main).replace(b'res://scripts/',b'res://../scripts/'),names),('ambiguous reference',emblem,a.read(emblem)+b'\npath="res://fake.ctex"\n',names),('broken project','assets/project.binary',a.read('assets/project.binary')[:-1],names)]
            receipt['negative_tests']=[]
            for label,key,changed,inventory in tests:
                try:audit_resources(lambda n:changed if n==key else a.read(n),inventory)
                except (ValueError,KeyError) as e:receipt['negative_tests'].append({'case':label,'rejected':True,'reason':str(e)})
                else:raise AssertionError('Accepted mutation: '+label)
            if decode:
                from PIL import Image
                name=next(n for n in names if n.endswith('.ctex') and 'emblem_fictional' in n)
                raw=a.read(name); changed_image=io.BytesIO()
                Image.new('RGB',(512,512),(17,24,31)).save(changed_image,format='WEBP',lossless=True)
                variants=[('wrong CTEX length',name,raw[:52]+struct.pack('<I',1)+raw[56:]),('wrong CTEX inner width',name,raw[:40]+struct.pack('<H',1)+raw[42:]),('invalid CTEX payload',name,raw[:56]+b'X'+raw[57:]),('different valid emblem',asset(ICON),changed_image.getvalue())]
                for label,key,changed in variants:
                    try:audit_textures(lambda n:changed if n==key else a.read(n),names)
                    except (ValueError,OSError) as e:receipt['negative_tests'].append({'case':label,'rejected':True,'reason':str(e)})
                    else:raise AssertionError('Accepted mutation: '+label)
    return receipt


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('archive');parser.add_argument('--negative-tests',action='store_true');parser.add_argument('--decode-textures',action='store_true');args=parser.parse_args()
    print(json.dumps(audit(args.archive,args.negative_tests,args.decode_textures),indent=2))
