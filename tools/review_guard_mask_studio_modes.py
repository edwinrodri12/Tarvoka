"""Independent PNG/resource audit of the actual four-mode Guard browser evidence."""
import argparse
import hashlib
import json
import math
import re
import struct
from pathlib import Path
from PIL import Image, ImageChops

MODES = ('original','rounded','continuous','pbr')
NAMES = ('V2_Mejilla_-1','V2_Mejilla_1','V2_ProteccionBarbilla')
BUDGETS = (5496,5656,5804,5804)
LAYOUTS = ((1280,720,False),(844,390,True))
BASES = ('http://127.0.0.1:8139/','https://edwinrodri12.github.io/Tarvoka/')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


# Keep this scope Guard-owned. The format is the same unencrypted Godot
# 4.3 PCK v2 independently audited by A08; no A08 module is imported.
PREFIX = 'res://scripts/ui/'
PACK_STEMS = ('BastionStudioAdapter','InfantryGuardMaskStudioModes',
              'InfantryGuardRoundedMaskReview','InfantryGuardContinuousMaskReview',
              'InfantryGuardMaskReliefReview','InfantryGuardHeadComparison',
              'InfantryGuardJawReview','InfantryGuardLowerMaskReview',
              'InfantryGuardMaskSurfaceReview','InfantryGuardFaceFinish',
              'InfantryGuardCurvedVisorReview','InfantryGuardEarSurfaceReview')
MAX_PACK = 128 * 1024 * 1024


def inspect_guard_pack(data, extra_stems=()):
    """Verify actual compiled resources and remaps, not source equivalence."""
    require(isinstance(extra_stems,(tuple,list)) and len(extra_stems)==len(set(extra_stems)) and all(s in ('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview','InfantryGuardVisorLaminateReview','InfantryGuardChestPanelReview','InfantryGuardPackTextileReview','InfantryGuardShoulderPanelReview','InfantryGuardSoleSurfaceReview','InfantryGuardEquipmentShellReview','InfantryGuardLegPanelReview','InfantryGuardLowerBodyReview','InfantryGuardUniformTextileReview','InfantryGuardKneeBadgeReview','InfantryGuardBootUpperReview','InfantryGuardToeCapReview') for s in extra_stems),'invalid optional Guard compiled resource request')
    require(100 <= len(data) <= MAX_PACK, 'invalid Guard PCK size')
    magic, version, major, minor, patch, flags, base = struct.unpack_from('<4sIIIIIQ', data)
    require((magic,version,major,minor,patch,flags)==(b'GDPC',2,4,3,0,0), 'unsupported/encrypted Guard PCK')
    count, = struct.unpack_from('<I', data, 96)
    require(100 <= base <= len(data) and 0 < count <= 20000, 'invalid Guard PCK index')
    pos=100; entries={}
    for _ in range(count):
        require(pos+4<=base,'truncated Guard PCK path')
        length,=struct.unpack_from('<I',data,pos);pos+=4
        require(0<length<=4096 and length%4==0 and pos+length+36<=base,'invalid Guard PCK path length')
        path=data[pos:pos+length].rstrip(b'\0').decode('utf-8');pos+=length
        require(path.startswith('res://') and '\0' not in path and path not in entries,'invalid/duplicate Guard PCK path')
        offset,size,checksum,entry_flags=struct.unpack_from('<QQ16sI',data,pos);pos+=36
        require(base+offset<=len(data) and size<=len(data)-base-offset,'Guard PCK resource out of bounds')
        entries[path]=(base+offset,size,checksum,entry_flags)
    require(pos<=base,'Guard PCK index overlaps data')
    resources={}; extents=[]
    for stem in (*PACK_STEMS,*extra_stems):
        compiled=PREFIX+stem+'.gdc'
        remap=PREFIX+stem+'.gd.remap'
        for path in (remap,compiled):
            require(path in entries,'missing compiled Guard resource: '+path)
            start,size,checksum,entry_flags=entries[path]
            require(entry_flags==0 and size>0,'encrypted/empty Guard resource: '+path)
            payload=data[start:start+size]
            require(hashlib.md5(payload).digest()==checksum,'Guard PCK internal MD5 mismatch: '+path)
            if path==remap:
                require(payload==('[remap]\n\npath="'+compiled+'"\n').encode(),'incorrect Guard remap: '+path)
            else:
                require(len(payload)>12 and payload[:4]==b'GDSC','missing compiled Guard header: '+path)
            extents.append((start,start+size,path))
            resources[path]={'bytes':size,'sha256':hashlib.sha256(payload).hexdigest(),'internal_md5':checksum.hex()}
    extents.sort()
    require(all(extents[i-1][1]<=extents[i][0] for i in range(1,len(extents))),'overlapping Guard compiled resources')
    return {'entry_count':count,'data_offset':base,'resources':resources}


def resource(value):
    return isinstance(value,str) and re.fullmatch(r'-?[1-9][0-9]{0,18}',value) is not None and -(2**63)<=int(value)<2**63


def pixel_delta(a,b,holder):
    require(a.size==b.size,'inconsistent frame size')
    require(isinstance(holder,list) and len(holder)==4 and all(type(v) in (int,float) and math.isfinite(v) and -.001<=v<=1.001 for v in holder),'invalid holder')
    w,h=a.size
    x0,y0,x1,y1=max(0,math.ceil(holder[0]*w)),max(0,math.ceil(holder[1]*h)),min(w,math.floor(holder[2]*w)),min(h,math.floor(holder[3]*h))
    require(x0<x1 and y0<y1,'empty model viewport')
    channels=ImageChops.difference(a.crop((x0,y0,x1,y1)),b.crop((x0,y0,x1,y1))).split()
    d=channels[0]
    for ch in channels[1:]:
        d=ImageChops.lighter(d,ch)
    return sum(d.histogram()[1:])


def audit(folder,commit,bundle=None,base=BASES[0]):
    require(base in BASES,'unsupported Guard mode origin')
    folder=Path(folder)
    r=json.loads((folder/'report.json').read_text())
    m=json.loads((folder/'studio-version.json').read_text())
    require(r.get('studio_base')==base,'wrong browser studio origin')
    require(re.fullmatch(r'[a-f0-9]{40}',commit) and r['source_commit']==m['source_commit']==commit,'wrong source')
    h=r['bundle_sha256']
    require(re.fullmatch(r'[a-f0-9]{64}',h) and m['bundle_sha256']==h,'wrong bundle identity')
    k=r['guard_mask_studio_modes_sha256']
    require(re.fullmatch(r'[a-f0-9]{64}',k) and m['guard_mask_studio_modes_sha256']==k,'wrong helper identity')
    packed_scripts=None
    if bundle:
        path=Path(bundle)
        require(0<path.stat().st_size<=MAX_PACK,'invalid Guard PCK size')
        data=path.read_bytes()
        require(hashlib.sha256(data).hexdigest()==h,'local package mismatch')
        packed_scripts=inspect_guard_pack(data)
    require(len(r['rows'])==2,'missing device')
    files=set(); summaries=[]; expected_mask_scrolls=0
    for row,(w,height,mobile) in zip(r['rows'],LAYOUTS):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile),'wrong layout')
        package=row['package']
        require(package['url']==base+'index.pck' and package['sha256']==h and type(package['bytes']) is int and 0<package['bytes']<=128*1024*1024,'invalid browser package receipt')
        if bundle:
            require(Path(bundle).stat().st_size==package['bytes'],'browser byte count mismatch')
        frames=row['frames']; require(len(frames)==9,'incomplete cycle')
        images=[]; warm={}; results=[]; last_serial=None
        holder=row['holder']; camera=row['camera']
        require(camera['active'] is True and resource(camera['actor']) and resource(camera['viewport']) and camera['lod']==8,'invalid camera identity')
        for i,f in enumerate(frames):
            j=i%4; mode=MODES[j]; name=f'{w}x{height}_{i}_{mode}.png'
            require(f['file']==name and name not in files and f['mode']==mode and f['triangles']==BUDGETS[j] and f['camera']==camera,'wrong mode/camera/budget')
            files.add(name); p=folder/name
            require(digest(p)==f['sha256'],'PNG digest mismatch')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'invalid screenshot')
                images.append(im.convert('RGBA'))
            parts=f['parts']; require(len(parts)==3 and tuple(p['name'] for p in parts)==NAMES,'incorrect parts')
            counts=(80,80,44) if j==0 else (160,160,44) if j==1 else (160,160,192)
            require(tuple(p['triangles'] for p in parts)==counts,'incorrect triangles')
            require(tuple(p['normal_map'] for p in parts)==(False,False,j==3),'incorrect normal maps')
            require(all(resource(p['mesh_id']) and resource(p['material_id']) for p in parts),'invalid resource')
            require(len({p['mesh_id'] for p in parts})==3,'aliased facial meshes')
            if i:
                q=f['receipt']
                require(type(q['serial']) is int and q['serial']>0 and (last_serial is None or q['serial']==last_serial+1),'invalid serial')
                last_serial=q['serial']
                require(q['previous']==(i-1)%4 and q['current']==j and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'wrong native callback')
            else:
                require(f['receipt'] is None,'unexpected initial callback')
            changed=pixel_delta(images[0],images[-1],holder)
            require(changed==f['changed'] and (changed==0 if j==0 else changed>=16),'incorrect pixel receipt')
            if i:
                require(pixel_delta(images[-2],images[-1],holder)>=16,'no visible adjacent transition')
            if mode in warm:
                first=warm[mode]
                require(parts==frames[first]['parts'] and pixel_delta(images[first],images[-1],holder)==0,'warm resource/raster changed')
            else:
                warm[mode]=i
            results.append(changed)
        p0,p1,p2,p3=[frames[i]['parts'] for i in range(4)]
        require(all(p0[k]['mesh_id']!=p1[k]['mesh_id'] and p0[k]['material_id']==p1[k]['material_id'] for k in (0,1)) and p0[2]==p1[2],'rounded scope')
        require(p1[:2]==p2[:2]==p3[:2] and p1[2]['mesh_id']!=p2[2]['mesh_id'] and p1[2]['material_id']==p2[2]['material_id'],'continuous scope')
        require(p2[2]['mesh_id']!=p3[2]['mesh_id'] and p2[2]['material_id']!=p3[2]['material_id'],'PBR resource scope')
        if mobile:
            setup=row['scroll_setup']
            v=setup['final']['visible']
            usable=(isinstance(v,list) and len(v)==4 and
                    all(type(x) in (int,float) and math.isfinite(x) and -.001<=x<=1.001 for x in v)
                    and (v[3]-v[1])*height>=12 and (v[2]-v[0])*w>=12)
            require(not usable,'mobile selector was not concealed before cycle')
            for move in setup['moves']:
                require(move['dir'] in (-1,1) and move['dir']*(move['after']['value']-move['before']['value'])>.1 and move['dir']*(move['buttonBefore'][1]-move['buttonAfter'][1])>0,'invalid concealment movement')
            require(all(type(f['scrolls']) is int and f['scrolls']>=0 for f in frames) and frames[0]['scrolls']==0 and frames[1]['scrolls']>0,'missing first actual selector reveal')
            expected_mask_scrolls=sum(f['scrolls'] for f in frames)
        else:
            require(row['scroll_setup'] is None,'unexpected desktop concealment')
        events=row['input']; kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')==kind for e in events)>=13,'missing actual pointer input')
        if mobile:
            require(any(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')=='touchmove' for e in events),'missing real touch drag')
        summaries.append({'width':w,'height':height,'changed_pixels':results,'exact_returns':2,'warm_reuse':True})
    require({p.name for p in folder.glob('*.png')}==files,'unexpected/missing screenshots')
    scrolls=[json.loads(line) for line in (folder/'mobile-scroll.jsonl').read_text().splitlines() if line.strip()]
    require(expected_mask_scrolls>0 and sum(s.get('key')=='mask_studio_mode' for s in scrolls)==expected_mask_scrolls,'missing or inconsistent actual new-control mobile scroll')
    for t in scrolls:
        require(t['dir'] in (-1,1) and t['dir']*(t['after']['value']-t['before']['value'])>.1 and t['dir']*(t['buttonBefore'][1]-t['buttonAfter'][1])>0,'invalid native scroll movement')
    return {'source_commit':commit,'bundle_sha256':h,'bundle_checked':bundle is not None,'frames':len(files),'views':summaries,'mobile_scrolls':len(scrolls),'packed_scripts':packed_scripts}


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('folder',type=Path);p.add_argument('--commit',required=True);p.add_argument('--bundle',type=Path)
    p.add_argument('--base-url',choices=BASES,default=BASES[0])
    args=p.parse_args();print(json.dumps(audit(args.folder,args.commit,args.bundle,args.base_url),indent=2))
