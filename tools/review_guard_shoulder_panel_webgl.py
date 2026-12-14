"""Independent decoded raster and trusted source/PCK proof for the paired shoulder control."""
import argparse,hashlib,json
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta,resource,require,inspect_guard_pack,BASES
from review_guard_visor_laminate_webgl import identity,usable,movement,native_serial
from review_guard_pack_textile_webgl import EXTRAS,KEYS,ATTACHMENTS,check_independent,verify_source_root
EXTRA='InfantryGuardShoulderPanelReview'
KEY='guard_shoulder_panel_sha256'
LAYERS=('helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile')
def verify_panels(p,on,actor):
    require(p['active'] is on and p['actor']==actor,'panel state')
    parts=p['parts'];hardware=p['hardware']
    require([q['name'] for q in parts]==['Hombrera_-1','Hombrera_1'] and all(q['triangles']==44 and resource(q['mesh_id']) and resource(q['material_id']) and all(q[k] is on for k in ('normal_map','albedo_map','roughness_map')) for q in parts) and len({q['mesh_id'] for q in parts})==2,'paired resources')
    require([q['visible'] for q in hardware]==[True,False,True,True,False,True] and all(type(q['visible']) is bool and resource(q['id']) and resource(q['mesh_id']) and resource(q['material_id']) for q in hardware) and len({q['id'] for q in hardware})==6,'shoulder hardware')
def check_pack(other,actor):
    p=other['pack_textile']
    require(p['active'] is True and p['actor']==actor and p['triangles']==100 and resource(p['mesh_id']) and resource(p['material_id']) and all(p[k] is True for k in ('normal_map','roughness_map','albedo_map')),'independent pack')
    require([q['name'] for q in p['attachments']]==ATTACHMENTS and [q['visible'] for q in p['attachments']]==[True,False,True,True,True,True,True] and all(resource(q['mesh_id']) and resource(q['material_id']) and type(q['visible']) is bool for q in p['attachments']),'pack hardware')
def audit(folder,bundle,source,source_root,base=BASES[0]):
    require(base in BASES,'origin')
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    require(100<=bundle.stat().st_size<=128*1024*1024,'PCK size')
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,(*EXTRAS,EXTRA))
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h and r['studio_base']==base,'source/package/origin')
    require(all(identity(r[k],64) and r[k]==m[k] for k in (*KEYS,KEY)),'source digest')
    verify_source_root(source_root,m)
    require(hashlib.sha256((Path(source_root)/'scripts'/'ui'/(EXTRA+'.gd')).read_bytes()).hexdigest()==m[KEY],'trusted shoulder source')
    require(len(r['rows'])==2,'layouts')
    files=set();results=[];scroll_count=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile) and row['package']=={'url':base+'index.pck','sha256':h,'bytes':len(data)},'layout/network')
        camera=row['camera'];holder=row['holder'];frames=row['frames']
        require(camera['active'] is False and camera['yaw']==180 and camera['lod']==8 and resource(camera['actor']) and resource(camera['viewport']),'front camera')
        require(len(frames)==5,'frames')
        original,coat=frames[0]['shoulders'],frames[1]['shoulders'];other=frames[0]['independent'];images=[];last=None
        check_independent({k:v for k,v in other.items() if k!='pack_textile'},camera['actor']);check_pack(other,camera['actor'])
        require(all(a['mesh_id']!=b['mesh_id'] and a['material_id']!=b['material_id'] for a,b in zip(original['parts'],coat['parts'])),'new resources')
        for i,f in enumerate(frames):
            on=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name;state=f['shoulders']
            require(f['file']==name and name not in files and f['active'] is on and f['camera']==camera and f['triangles']==5496 and f['meshes']==67 and f['transparent']==0,'frame identity')
            files.add(name);verify_panels(state,on,camera['actor'])
            require(state==(coat if on else original) and state['hardware']==original['hardware'] and f['independent']==other,'resource drift')
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'PNG dimensions');images.append(im.convert('RGBA'))
            n=pixel_delta(images[0],images[-1],holder)
            require(n==f['changed'] and (n>=16 if on else n==0),'raster')
            if i>=2:require(pixel_delta(images[i%2],images[-1],holder)==0,'warm/restored raster')
            require(type(f['scrolls']) is int and f['scrolls']>=0,'scroll count')
            if i:
                q=f['receipt'];require(native_serial(q,last) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'shoulder callback');last=q['serial']
            else:require(f['receipt'] is None,'unexpected initial callback')
        require(len(row['panel_receipts'])==10,'independent panel cycles')
        serials={}
        for (key,on),x in zip(((k,on) for k in LAYERS for on in (False,True)),row['panel_receipts']):
            q=x['receipt'];require(x['key']==key and x['shoulders']==coat and native_serial(q,serials.get(key)) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'panel callback');serials[key]=q['serial']
            require(set(x['layers'])==set(LAYERS),'panel inventory')
            for k in LAYERS:
                v=x['layers'][k];require(v['active'] is (on if k==key else True),'panel state')
                if k!=key or on:require(v==other[k],'panel resource drift')
        require(len(row['mode_receipts'])==4,'mask cycles');last=None
        for j,x in enumerate(row['mode_receipts'],1):
            q=x['receipt'];require(x['shoulders']==coat and x['mode']==('original','rounded','continuous','pbr')[j%4] and x['triangles']==(5496,5656,5804,5804)[j%4] and native_serial(q,last) and q['previous']==j-1 and q['current']==j%4 and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'mask callback');last=q['serial']
            require(x['layers']=={k:other[k] for k in LAYERS},'mask changed other finish')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')==kind for e in row['input'])>=26,'trusted input')
        if mobile:
            setup=row['scroll_setup'];require(not usable(setup['final']['visible'],w,height) and all(movement(t) for t in setup['moves']),'concealment')
            require(frames[0]['scrolls']==0 and frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')=='touchmove' for e in row['input']),'real mobile reveal')
            scroll_count=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop concealment')
        results.append({'width':w,'height':height,'pixels':frames[1]['changed'],'exact_returns':2})
    require(files=={p.name for p in root.glob('*.png')},'PNG inventory')
    traces=[json.loads(line) for line in (root/'mobile-scroll.jsonl').read_text().splitlines() if line.strip()]
    require(scroll_count>0 and sum(t.get('key')=='shoulder_panel' for t in traces)==scroll_count and all(movement(t) for t in traces),'scroll evidence')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'source_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--source-root',required=True);p.add_argument('--base-url',choices=BASES,default=BASES[0])
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.source_root,a.base_url),indent=2))
