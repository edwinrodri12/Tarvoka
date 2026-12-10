"""Independent decoding of actual two-layout optical visor pointer proof."""
import argparse, hashlib, json
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta, resource, require, inspect_guard_pack, BASES

def audit(folder, bundle, source, base=BASES[0]):
    require(base in BASES,'unsupported Guard origin')
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    require(100<=bundle.stat().st_size<=128*1024*1024,'invalid PCK size')
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview','InfantryGuardVisorLaminateReview'))
    require(r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h,'source/package mismatch')
    require(r['studio_base']==base,'wrong browser origin')
    require(all(r[k]==m[k] for k in ('guard_ear_panel_sha256','guard_helmet_panel_sha256','guard_visor_laminate_sha256')),'panel source mismatch')
    require(len(r['rows'])==2,'missing layout')
    files=set();results=[]
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile),'wrong layout')
        require(row['package']=={'url':base+'index.pck','sha256':h,'bytes':bundle.stat().st_size},'wrong actual native transfer')
        camera=row['camera'];holder=row['holder']
        require(camera['active'] is True and camera['yaw']==90 and resource(camera['actor']) and resource(camera['viewport']),'wrong profile camera')
        frames=row['frames'];require(len(frames)==5,'incomplete toggles')
        images=[];last=None;original=frames[0]['visor'];coat=frames[1]['visor']
        require(original['actor']==coat['actor']==camera['actor'],'wrong visor owner')
        require(original['mesh_id']!=coat['mesh_id'] and original['material_id']!=coat['material_id'],'no new actual optical resource')
        helmet=frames[0]['helmet'];ears=frames[0]['ears'];mask=frames[0]['mask']
        require(helmet['active'] is True and helmet['normal_map'] is True and helmet['triangles']==320 and ears['active'] is True and mask['mode']=='original','panel prerequisites')
        for i,f in enumerate(frames):
            active=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name
            require(f['file']==name and f['active'] is active and f['camera']==camera and f['triangles']==5496,'wrong frame state')
            files.add(name)
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'bad PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'invalid PNG')
                images.append(im.convert('RGBA'))
            state=f['visor'];require(state==(coat if active else original) and state['active'] is active and state['actor']==camera['actor'],'wrong resource state')
            require(state['triangles']==112 and state['albedo_map'] is active and state['roughness_map'] is active and state['reflection_hidden'] is True and resource(state['mesh_id']) and resource(state['material_id']),'wrong optical resources')
            require(f['other_parts']==frames[0]['other_parts'] and f['helmet']==helmet and f['ears']==ears and f['mask']==mask,'unrelated layer change')
            delta=pixel_delta(images[0],images[-1],holder)
            require(delta==f['changed'] and (delta>=16 if active else delta==0),'wrong actual raster')
            if i>=2:require(pixel_delta(images[i%2],images[-1],holder)==0,'warm/restore raster changed')
            if i:
                q=f['receipt']
                require(type(q['serial']) is int and q['serial']>0 and (last is None or q['serial']==last+1),'wrong serial')
                last=q['serial']
                require(q['requested'] is active and q['active'] is active and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'wrong native callback')
            else:require(f['receipt'] is None,'unexpected callback')
        require(len(row['panel_receipts'])==4,'missing independent panel cycles')
        for (key,on),x in zip((('helmet_panel',False),('helmet_panel',True),('ear_panel',False),('ear_panel',True)),row['panel_receipts']):
            q=x['receipt'];require(x['key']==key and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')) and x['visor']==coat,'panel altered optical resources')
            selected='helmet' if key=='helmet_panel' else 'ears';other='ears' if selected=='helmet' else 'helmet'
            require(x[selected]['active'] is on and x[other]==(ears if other=='ears' else helmet),'unrelated panel change')
            if on:require(x[selected]==(helmet if selected=='helmet' else ears),'warm panel not restored')
        require(len(row['mode_receipts'])==4,'missing independent mask cycle')
        for j,x in enumerate(row['mode_receipts'],1):
            require(x['mode']==('original','rounded','continuous','pbr')[j%4] and x['visor']==coat and x['ears']==ears and x['helmet']==helmet and x['triangles']==(5496,5656,5804,5804)[j%4],'mask altered optical state')
            q=x['receipt'];require(q['previous']==j-1 and q['current']==j%4 and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'invalid mask callback')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('kind')==kind and e.get('target')=='CANVAS' for e in row['input']) >=19,'missing trusted pointer input')
        if mobile:
            require(frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('kind')=='touchmove' and e.get('target')=='CANVAS' for e in row['input']),'missing mobile reveal')
        results.append({'width':w,'height':height,'pixels':frames[1]['changed'],'exact_returns':2,'warm':True,'mask_modes':4})
    require(files=={p.name for p in root.glob('*.png')},'unexpected PNG')
    scrolls=[json.loads(l) for l in (root/'mobile-scroll.jsonl').read_text().splitlines() if l.strip()]
    require(sum(x.get('key')=='visor_laminate' for x in scrolls)==sum(f['scrolls'] for f in r['rows'][1]['frames']),'wrong mobile visor scroll count')
    for x in scrolls:require(x['dir']*(x['after']['value']-x['before']['value'])>.1 and x['dir']*(x['buttonBefore'][1]-x['buttonAfter'][1])>0,'invalid actual scrollbar')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True)
    p.add_argument('--base-url',choices=BASES,default=BASES[0])
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.base_url),indent=2))
