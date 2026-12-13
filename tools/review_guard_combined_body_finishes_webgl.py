"""Independent decoded proof of four combinations of optional body finishes."""
import argparse,hashlib,json
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import pixel_delta,resource,require,inspect_guard_pack,BASES
from review_guard_visor_laminate_webgl import identity,usable,movement,native_serial
from review_guard_pack_textile_webgl import EXTRAS,KEYS,check_independent,verify_source_root
from review_guard_shoulder_panel_webgl import EXTRA,KEY,verify_panels,check_pack
HELPERS=(('InfantryGuardSoleSurfaceReview','guard_sole_surface_sha256'),('InfantryGuardEquipmentShellReview','guard_equipment_shell_sha256'),(EXTRA,KEY),('BastionStudioAdapter','guard_studio_sha256'))
LAYERS=('helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile','shoulder_panel')
NAMES=('sole_surface','equipment_shell')
STATES=((False,False),(True,False),(True,True),(False,True),(False,False),(False,True),(True,True),(True,False),(False,False))
TOGGLES=('sole_surface','equipment_shell','sole_surface','equipment_shell','equipment_shell','sole_surface','equipment_shell','sole_surface')
def check_detail(p,key,on,actor):
    sole=key=='sole_surface'
    require(p['active'] is on and p['actor']==actor,'detail state')
    parts=p['parts'];hardware=p['hardware']
    names=['V2_Suela_-1','V2_Suela_1'] if sole else ['ReceptorFusil','CulataFusil','OpticaFusil','V2_GuardamanosFusil']
    require([q['name'] for q in parts]==names,'detail inventory')
    for i,q in enumerate(parts):
        require(q['triangles']==(64 if sole else 44 if on and i<3 else 12) and resource(q['mesh_id']) and resource(q['material_id']) and all(q[k] is on for k in ('normal_map','albedo_map','roughness_map')),'detail resources')
        if not sole:require(q['contact'] is (i==3),'contact identity')
    if sole:require([q['visible'] for q in hardware]==[True,True,False,True,True,True,False,True] and all(type(q['visible']) is bool for q in hardware),'sole visibility')
    else:require(p['triangle_delta']==(96 if on else 0),'geometry delta')
    require(len(hardware)==(8 if sole else 7) and all(resource(q['id']) and resource(q['mesh_id']) and resource(q['material_id']) for q in hardware) and len({q['id'] for q in hardware})==len(hardware),'retained hardware')
def audit(folder,bundle,source,source_root,base=BASES[0]):
    require(base in BASES,'origin')
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    require(100<=bundle.stat().st_size<=128*1024*1024,'PCK size')
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,(*EXTRAS,EXTRA,*[s for s,_ in HELPERS[:2]]))
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h and r['studio_base']==base,'source/package/origin')
    require(all(identity(r[k],64) and r[k]==m[k] for k in (*KEYS,*[k for _,k in HELPERS])),'source digest')
    verify_source_root(source_root,m)
    for stem,key in HELPERS:require(hashlib.sha256((Path(source_root)/'scripts'/'ui'/(stem+'.gd')).read_bytes()).hexdigest()==m[key],'trusted detail source '+stem)
    require(len(r['rows'])==2,'layouts')
    files=set();results=[];scroll_count=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile) and row['package']=={'url':base+'index.pck','sha256':h,'bytes':len(data)},'layout/network')
        camera=row['camera'];holder=row['holder'];frames=row['frames'];actor=camera['actor']
        require(camera['active'] is False and camera['yaw']==180 and camera['lod']==8 and resource(actor) and resource(camera['viewport']),'front camera')
        require(len(frames)==len(STATES),'frames')
        other=frames[0]['independent'];check_independent({k:v for k,v in other.items() if k not in ('pack_textile','shoulder_panel')},actor);check_pack(other,actor);verify_panels(other['shoulder_panel'],True,actor)
        images={};resources={};previous=None;serials={};deltas=[]
        for i,(f,state) in enumerate(zip(frames,STATES)):
            name=f'{w}x{height}_{i}.png';p=root/name;key=TOGGLES[i-1] if i else None
            require(f['file']==name and name not in files and tuple(f['state'])==state and all(type(x) is bool for x in f['state']) and f['key']==key and f['camera']==camera and f['triangles']==5496+(96 if state[1] else 0) and f['meshes']==67 and f['transparent']==0 and f['independent']==other,'frame identity')
            files.add(name);require(set(f['details'])==set(NAMES),'detail keys')
            for k,on in zip(NAMES,state):
                d=f['details'][k];check_detail(d,k,on,actor)
                if (k,on) in resources:require(d==resources[(k,on)],'resource drift')
                else:resources[(k,on)]=d
                original=resources[(k,False)]
                require(d['hardware']==original['hardware'],'hardware drift')
                if on:
                    for a,b in zip(d['parts'],original['parts']):
                        require(a['material_id']!=b['material_id'] and ((a['mesh_id']==b['mesh_id']) if k=='equipment_shell' and a['contact'] else (a['mesh_id']!=b['mesh_id'])),'changed material or contact geometry')
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'PNG dimensions');image=im.convert('RGBA')
            changed=0 if previous is None else pixel_delta(previous,image,holder)
            require(changed==f['changed'] and (changed>=16 if i else changed==0),'raster change')
            if state in images:require(pixel_delta(images[state],image,holder)==0,'exact state restore')
            else:images[state]=image
            previous=image;deltas.append(changed)
            require(type(f['scrolls']) is int and f['scrolls']>=0,'scroll count')
            if i:
                q=f['receipt'];on=state[NAMES.index(key)]
                require(native_serial(q,serials.get(key)) and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'native callback')
                serials[key]=q['serial']
            else:require(f['receipt'] is None and f['scrolls']==0,'initial callback')
        require(len(images)==4 and len(resources)==4,'four combinations')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')==kind for e in row['input'])>=18,'trusted input')
        if mobile:
            setup=row['scroll_setup'];require(not usable(setup['final']['visible'],w,height) and all(movement(t) for t in setup['moves']),'concealment')
            require(frames[1]['scrolls']>0 and any(e.get('trusted') is True and e.get('target')=='CANVAS' and e.get('kind')=='touchmove' for e in row['input']),'mobile reveal')
            scroll_count=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop concealment')
        results.append({'width':w,'height':height,'deltas':deltas,'exact_returns':5,'states':4})
    require(files=={p.name for p in root.glob('*.png')},'PNG inventory')
    traces=[json.loads(line) for line in (root/'mobile-scroll.jsonl').read_text().splitlines() if line.strip()]
    require(scroll_count>0 and sum(t.get('key') in NAMES for t in traces)==scroll_count and all(movement(t) for t in traces),'scroll evidence')
    return {'source_commit':source,'bundle_sha256':h,'bundle_checked':True,'source_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--source-root',required=True);p.add_argument('--base-url',choices=BASES,default=BASES[0])
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.source_root,a.base_url),indent=2))
