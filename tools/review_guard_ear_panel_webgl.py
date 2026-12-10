"""Independent decoding of actual two-layout ear pointer proof."""
import argparse, hashlib, json, struct
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta, resource, require

PREFIX = 'res://scripts/ui/'
PACK_STEMS = ('BastionStudioAdapter','InfantryGuardMaskStudioModes',
              'InfantryGuardRoundedMaskReview','InfantryGuardContinuousMaskReview',
              'InfantryGuardMaskReliefReview','InfantryGuardHeadComparison',
              'InfantryGuardJawReview','InfantryGuardLowerMaskReview',
              'InfantryGuardMaskSurfaceReview','InfantryGuardFaceFinish',
              'InfantryGuardCurvedVisorReview','InfantryGuardEarSurfaceReview',
              'InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview')
MAX_PACK = 128 * 1024 * 1024


def inspect_guard_pack(data):
    """Verify actual compiled resources and remaps, not source equivalence."""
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
    for stem in PACK_STEMS:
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



def audit(folder, bundle, source):
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data)
    require(r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h,'source/package mismatch')
    require(r['guard_ear_panel_sha256']==m['guard_ear_panel_sha256'],'ear source mismatch')
    require(len(r['rows'])==2,'missing layout')
    files=set();results=[]
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile),'wrong layout')
        require(row['package']=={'url':'http://127.0.0.1:8139/index.pck','sha256':h,'bytes':bundle.stat().st_size},'wrong actual native transfer')
        camera=row['camera'];holder=row['holder']
        require(camera['active'] is True and camera['yaw']==90 and resource(camera['actor']) and resource(camera['viewport']),'wrong profile camera')
        frames=row['frames'];require(len(frames)==5,'incomplete toggles')
        images=[];last=None;original=frames[0]['ears'];coat=frames[1]['ears']
        require(original['actor']==coat['actor']==camera['actor'],'wrong ear owner')
        require([x['name'] for x in original['parts']]==[x['name'] for x in coat['parts']]==['V2_OrejeraMoldeada_-1','V2_OrejeraMoldeada_1'],'wrong bilateral scope')
        require(all(o['mesh_id']!=c['mesh_id'] and o['material_id']!=c['material_id'] for o,c in zip(original['parts'],coat['parts'])),'no new actual ear resource')
        helmet=frames[0]['helmet'];require(helmet['active'] is True and helmet['normal_map'] is True and helmet['triangles']==320,'helmet prerequisite')
        for i,f in enumerate(frames):
            active=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name
            require(f['file']==name and f['active'] is active and f['camera']==camera and f['triangles']==5496,'wrong frame state')
            files.add(name)
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'bad PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'invalid PNG')
                images.append(im.convert('RGBA'))
            state=f['ears'];require(state==(coat if active else original) and state['active'] is active and state['actor']==camera['actor'],'wrong resource state')
            require(len(state['parts'])==2 and all(x['triangles']==160 and x['normal_map'] is active and resource(x['mesh_id']) and resource(x['material_id']) for x in state['parts']),'wrong bilateral resources')
            require(f['other_parts']==frames[0]['other_parts'] and f['helmet']==helmet,'unrelated head or helmet change')
            delta=pixel_delta(images[0],images[-1],holder)
            require(delta==f['changed'] and (delta>=16 if active else delta==0),'wrong actual raster')
            if i>=2:require(pixel_delta(images[i%2],images[-1],holder)==0,'warm/restore raster changed')
            if i:
                q=f['receipt']
                require(type(q['serial']) is int and q['serial']>0 and (last is None or q['serial']==last+1),'wrong serial')
                last=q['serial']
                require(q['requested'] is active and q['active'] is active and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'wrong native callback')
            else:require(f['receipt'] is None,'unexpected callback')
        require(len(row['helmet_receipts'])==2,'missing independent helmet cycle')
        for on,x in zip((False,True),row['helmet_receipts']):
            q=x['receipt'];require(q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')) and x['ears']==coat and x['helmet']['active'] is on,'helmet altered ear resources')
            if on:require(x['helmet']==helmet,'warm helmet not restored')
        require(len(row['mode_receipts'])==4,'missing independent mask cycle')
        for j,x in enumerate(row['mode_receipts'],1):
            require(x['mode']==('original','rounded','continuous','pbr')[j%4] and x['ears']==coat and x['helmet']==helmet and x['triangles']==(5496,5656,5804,5804)[j%4],'mask altered ear state')
            q=x['receipt'];require(q['previous']==j-1 and q['current']==j%4 and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'invalid mask callback')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('kind')==kind and e.get('target')=='CANVAS' for e in row['input'])>=15,'missing trusted pointer input')
        if mobile:
            require(frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('kind')=='touchmove' and e.get('target')=='CANVAS' for e in row['input']),'missing mobile reveal')
        results.append({'width':w,'height':height,'pixels':frames[1]['changed'],'exact_returns':2,'warm':True,'mask_modes':4})
    require(files=={p.name for p in root.glob('*.png')},'unexpected PNG')
    scrolls=[json.loads(l) for l in (root/'mobile-scroll.jsonl').read_text().splitlines() if l.strip()]
    require(sum(x.get('key')=='ear_panel' for x in scrolls)==sum(f['scrolls'] for f in r['rows'][1]['frames']),'wrong mobile ear scroll count')
    for x in scrolls:require(x['dir']*(x['after']['value']-x['before']['value'])>.1 and x['dir']*(x['buttonBefore'][1]-x['buttonAfter'][1])>0,'invalid actual scrollbar')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True)
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit),indent=2))
