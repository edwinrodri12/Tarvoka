"""Independently decode actual pack textile WebGL raster and native resource receipts."""
import argparse, hashlib, json
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta, resource, require, inspect_guard_pack, BASES
from review_guard_visor_laminate_webgl import identity, usable, movement, native_serial
from review_guard_chest_panel_webgl import check_independent as check_base_layers
EXTRAS=('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview','InfantryGuardVisorLaminateReview','InfantryGuardChestPanelReview','InfantryGuardPackTextileReview')
KEYS=('guard_pack_textile_sha256','guard_chest_panel_sha256','guard_visor_laminate_sha256','guard_ear_panel_sha256','guard_helmet_panel_sha256')
ATTACHMENTS=['V3_IdentidadMochilaMapa','V2_FaccionMochilaDorsal','V2_CierreMochila','V2_CinchaPortaequipo_-1','V2_CinchaPortaequipo_1','V2_FaccionCincha_-1','V2_FaccionCincha_1']
def check_independent(o,actor):
    chest=o['chest_panel']
    check_base_layers({k:v for k,v in o.items() if k!='chest_panel'},actor)
    require(chest['active'] is True and chest['actor']==actor and chest['triangles']==48 and all(chest[k] is True for k in ('normal_map','albedo_map','roughness_map')) and resource(chest['mesh_id']) and resource(chest['material_id']),'independent chest resources')
    require([b['name'] for b in chest['badges']]==['V2_FaccionPechoArticulada','V3_IdentidadPechoMapa'] and chest['badges'][1]['visible'] is True and all(resource(b['mesh_id']) and resource(b['material_id']) and type(b['visible']) is bool for b in chest['badges']),'independent chest badges')

def verify_source_root(root,manifest):
    """Bind browser claims to the trusted source checkout, not just each other."""
    root=Path(root)
    for key,stem in zip(KEYS,reversed(EXTRAS)):
        path=root/'scripts'/'ui'/(stem+'.gd')
        require(path.is_file(),'missing trusted source: '+stem)
        require(hashlib.sha256(path.read_bytes()).hexdigest()==manifest[key],
                'trusted source digest mismatch: '+stem)

def audit(folder,bundle,source,base=BASES[0],source_root=None):
    require(base in BASES,'unsupported origin')
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    require(100<=bundle.stat().st_size<=128*1024*1024,'PCK size')
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,EXTRAS)
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h,'source/package mismatch')
    require(r['studio_base']==base and all(identity(r[k],64) and r[k]==m[k] for k in KEYS),'origin/source digest mismatch')
    if source_root is not None:verify_source_root(source_root,m)
    require(len(r['rows'])==2,'missing layout')
    files=set();results=[];scroll_count=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile),'layout')
        require(row['package']=={'url':base+'index.pck','sha256':h,'bytes':len(data)},'network package mismatch')
        camera=row['camera'];holder=row['holder'];frames=row['frames']
        require(camera['active'] is False and camera['yaw']==0 and camera['lod']==8 and resource(camera['actor']) and resource(camera['viewport']),'body camera')
        require(len(frames)==5,'missing frames')
        base_state,coat=frames[0]['textile'],frames[1]['textile'];other=frames[0]['independent'];images=[];last=None
        require(base_state['mesh_id']!=coat['mesh_id'] and base_state['material_id']!=coat['material_id'],'missing new resources')
        check_independent(other,camera['actor'])
        for i,f in enumerate(frames):
            on=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name;state=f['textile']
            require(f['file']==name and name not in files and f['active'] is on and f['camera']==camera and f['triangles']==5496 and f['meshes']==67 and f['transparent']==0,'frame identity')
            files.add(name)
            require(state==(coat if on else base_state) and state['active'] is on and state['actor']==camera['actor'] and state['triangles']==100 and all(state[k] is on for k in ('normal_map','roughness_map','albedo_map')) and resource(state['mesh_id']) and resource(state['material_id']),'pack resources')
            badges=state['attachments']
            require(badges==base_state['attachments'] and [x['name'] for x in badges]==ATTACHMENTS and [b['visible'] for b in badges]==[True,False,True,True,True,True,True] and all(resource(b['mesh_id']) and resource(b['material_id']) and type(b['visible']) is bool for b in badges),'faction badges')
            require(f['independent']==other,'unrelated material or body change')
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'PNG size')
                images.append(im.convert('RGBA'))
            n=pixel_delta(images[0],images[-1],holder)
            require(n==f['changed'] and (n>=16 if on else n==0),'actual raster')
            if i>=2:require(pixel_delta(images[i%2],images[-1],holder)==0,'warm/restored raster')
            require(type(f['scrolls']) is int and f['scrolls']>=0,'scroll count')
            if i:
                q=f['receipt'];require(native_serial(q,last) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'pack callback');last=q['serial']
            else:require(f['receipt'] is None,'unexpected initial receipt')
        layer_keys={'helmet_panel':'helmet','ear_panel':'ears','visor_laminate':'visor','chest_panel':'chest'}
        require(len(row['panel_receipts'])==8,'independent panel cycles')
        serials={}
        for (key,on),x in zip(((k,on) for k in layer_keys for on in (False,True)),row['panel_receipts']):
            q=x['receipt'];require(x['key']==key and x['textile']==coat and native_serial(q,serials.get(key)) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'panel callback')
            serials[key]=q['serial']
            for k,v in layer_keys.items():
                require(x[v]['active'] is (on if k==key else True),'panel state')
                if k!=key or on:require(x[v]==other[k],'panel resources changed')
        require(len(row['mode_receipts'])==4,'mask cycles');last=None
        for j,x in enumerate(row['mode_receipts'],1):
            q=x['receipt'];require(x['textile']==coat and x['mode']==('original','rounded','continuous','pbr')[j%4] and x['triangles']==(5496,5656,5804,5804)[j%4] and native_serial(q,last) and q['previous']==j-1 and q['current']==j%4 and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'mask callback');last=q['serial']
            for k,v in layer_keys.items():require(x[v]==other[k],'mask changed panel')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')==kind for e in row['input'])>=24,'trusted input')
        if mobile:
            setup=row['scroll_setup'];require(not usable(setup['final']['visible'],w,height) and all(movement(t) for t in setup['moves']),'concealment')
            require(frames[0]['scrolls']==0 and frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')=='touchmove' for e in row['input']),'mobile reveal')
            scroll_count=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop scroll')
        results.append({'width':w,'height':height,'pixels':frames[1]['changed'],'exact_returns':2,'warm':True})
    require(files=={p.name for p in root.glob('*.png')},'unexpected images')
    traces=[json.loads(line) for line in (root/'mobile-scroll.jsonl').read_text().splitlines() if line.strip()]
    require(scroll_count>0 and sum(x.get('key')=='pack_textile' for x in traces)==scroll_count and all(movement(t) for t in traces),'scroll receipt mismatch')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'source_checked':source_root is not None,'frames':len(files),'rows':results,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--base-url',choices=BASES,default=BASES[0])
    p.add_argument('--source-root',help='Trusted checkout used to build this PCK')
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.base_url,a.source_root),indent=2))
