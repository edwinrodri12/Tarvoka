"""Independently decode actual chest WebGL raster and native resource receipts."""
import argparse, hashlib, json
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta, resource, require, inspect_guard_pack, BASES
from review_guard_visor_laminate_webgl import identity, usable, movement, native_serial
EXTRAS=('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview','InfantryGuardVisorLaminateReview','InfantryGuardChestPanelReview')
KEYS=('guard_chest_panel_sha256','guard_visor_laminate_sha256','guard_ear_panel_sha256','guard_helmet_panel_sha256')
INDEPENDENT_KEYS={'lower_body_review','shell_review','head_review','helmet_panel','ear_panel','visor_laminate','mask_studio_mode','mask_surface_review','armor_finish','pack_finish'}
def check_independent(o,actor):
    require(set(o)==INDEPENDENT_KEYS,'missing independent layer')
    for key,counts in (('lower_body_review',[44]*5),('shell_review',[320,176,264]),('head_review',[112,112,160,160,12])):
        layer=o[key];parts=layer['parts']
        require(layer['active'] is True and [p['triangles'] for p in parts]==counts and len({p['name'] for p in parts})==len(parts),'invalid independent '+key)
        require(all(resource(p['mesh_id']) and resource(p['material_id']) and p['opaque'] is True and p['visible'] is (key!='head_review' or j<4) for j,p in enumerate(parts)),'invalid independent resources '+key)
    hp=o['head_review']['parts'];shell=o['shell_review']['parts'][0];helmet=o['helmet_panel'];ears=o['ear_panel'];visor=o['visor_laminate']
    require(all(q['active'] is True and q['actor']==actor for q in (helmet,ears,visor)) and o['mask_studio_mode']['mode']=='original','layer prerequisites')
    require(helmet['triangles']==320 and helmet['normal_map'] is True and helmet['mesh_id']==shell['mesh_id'] and helmet['material_id']==shell['material_id'],'helmet resource mismatch')
    require(len(ears['parts'])==2 and all(p['triangles']==160 and p['normal_map'] is True and p['mesh_id']==hp[j+2]['mesh_id'] and p['material_id']==hp[j+2]['material_id'] for j,p in enumerate(ears['parts'])),'ear resource mismatch')
    require(visor['triangles']==112 and all(visor[k] is True for k in ('albedo_map','roughness_map','reflection_hidden')) and visor['mesh_id']==hp[1]['mesh_id'] and visor['material_id']==hp[1]['material_id'],'visor resource mismatch')
    armor=o['armor_finish']['parts'];pack=o['pack_finish']
    require([p['name'] for p in armor]==['Hombrera_-1','V3_IdentidadRodillaMapa_-1','Hombrera_1','V3_IdentidadRodillaMapa_1'] and all(type(p['triangles']) is int and p['triangles']>0 and p['visible'] is True and p['opaque'] is True for p in armor),'invalid armor finish')
    require(all(pack[k] is True for k in ('panel_visible','clasp_visible','legacy_hidden','same_material','opaque')) and all(type(pack[k]) is int and pack[k]>0 for k in ('panel_triangles','clasp_triangles')),'invalid pack finish')
    # The original mask surface may be inactive, but its actual original geometry is still reported.
    mask=o['mask_surface_review']
    require(mask['active'] is False and [p['triangles'] for p in mask['parts']]==[44,80,80] and all(resource(p['mesh_id']) and resource(p['material_id']) and p['opaque'] is True and p['visible'] is True for p in mask['parts']),'invalid original mask resources')

def audit(folder,bundle,source,base=BASES[0]):
    require(base in BASES,'unsupported origin')
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    require(100<=bundle.stat().st_size<=128*1024*1024,'PCK size')
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,EXTRAS)
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h,'source/package mismatch')
    require(r['studio_base']==base and all(identity(r[k],64) and r[k]==m[k] for k in KEYS),'origin/source digest mismatch')
    require(len(r['rows'])==2,'missing layout')
    files=set();results=[];scroll_count=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile),'layout')
        require(row['package']=={'url':base+'index.pck','sha256':h,'bytes':len(data)},'network package mismatch')
        camera=row['camera'];holder=row['holder'];frames=row['frames']
        require(camera['active'] is False and camera['yaw']==180 and camera['lod']==8 and resource(camera['actor']) and resource(camera['viewport']),'body camera')
        require(len(frames)==5,'missing frames')
        base_state,coat=frames[0]['chest'],frames[1]['chest'];other=frames[0]['independent'];images=[];last=None
        require(base_state['mesh_id']!=coat['mesh_id'] and base_state['material_id']!=coat['material_id'],'missing new resources')
        check_independent(other,camera['actor'])
        for i,f in enumerate(frames):
            on=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name;state=f['chest']
            require(f['file']==name and name not in files and f['active'] is on and f['camera']==camera and f['triangles']==5496 and f['meshes']==67 and f['transparent']==0,'frame identity')
            files.add(name)
            require(state==(coat if on else base_state) and state['active'] is on and state['actor']==camera['actor'] and state['triangles']==48 and all(state[k] is on for k in ('normal_map','roughness_map','albedo_map')) and resource(state['mesh_id']) and resource(state['material_id']),'chest resources')
            badges=state['badges']
            require(badges==base_state['badges'] and [x['name'] for x in badges]==['V2_FaccionPechoArticulada','V3_IdentidadPechoMapa'] and badges[1]['visible'] is True and all(resource(b['mesh_id']) and resource(b['material_id']) and type(b['visible']) is bool for b in badges),'faction badges')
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
                q=f['receipt'];require(native_serial(q,last) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'chest callback');last=q['serial']
            else:require(f['receipt'] is None,'unexpected initial receipt')
        layer_keys={'helmet_panel':'helmet','ear_panel':'ears','visor_laminate':'visor'}
        require(len(row['panel_receipts'])==6,'independent panel cycles')
        serials={}
        for (key,on),x in zip(((k,on) for k in layer_keys for on in (False,True)),row['panel_receipts']):
            q=x['receipt'];require(x['key']==key and x['chest']==coat and native_serial(q,serials.get(key)) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'panel callback')
            serials[key]=q['serial']
            for k,v in layer_keys.items():
                require(x[v]['active'] is (on if k==key else True),'panel state')
                if k!=key or on:require(x[v]==other[k],'panel resources changed')
        require(len(row['mode_receipts'])==4,'mask cycles');last=None
        for j,x in enumerate(row['mode_receipts'],1):
            q=x['receipt'];require(x['chest']==coat and x['mode']==('original','rounded','continuous','pbr')[j%4] and x['triangles']==(5496,5656,5804,5804)[j%4] and native_serial(q,last) and q['previous']==j-1 and q['current']==j%4 and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'mask callback');last=q['serial']
            for k,v in layer_keys.items():require(x[v]==other[k],'mask changed panel')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')==kind for e in row['input'])>=21,'trusted input')
        if mobile:
            setup=row['scroll_setup'];require(not usable(setup['final']['visible'],w,height) and all(movement(t) for t in setup['moves']),'concealment')
            require(frames[0]['scrolls']==0 and frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')=='touchmove' for e in row['input']),'mobile reveal')
            scroll_count=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop scroll')
        results.append({'width':w,'height':height,'pixels':frames[1]['changed'],'exact_returns':2,'warm':True})
    require(files=={p.name for p in root.glob('*.png')},'unexpected images')
    traces=[json.loads(line) for line in (root/'mobile-scroll.jsonl').read_text().splitlines() if line.strip()]
    require(scroll_count>0 and sum(x.get('key')=='chest_panel' for x in traces)==scroll_count and all(movement(t) for t in traces),'scroll receipt mismatch')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--base-url',choices=BASES,default=BASES[0])
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.base_url),indent=2))
