"""Independent raster, source and compiled-package proof for the optional leg PBR."""
import argparse,hashlib,json,math
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import require,resource,pixel_delta,inspect_guard_pack,BASES
from review_guard_visor_laminate_webgl import identity,usable,movement,native_serial
from review_guard_pack_textile_webgl import EXTRAS,check_independent
from review_guard_shoulder_panel_webgl import verify_panels,check_pack
NAMES=('Rodillera_-1','Rodillera_1','BolsilloPierna_-1','BolsilloPierna_1')
LAYERS=('helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile','shoulder_panel')
STEMS=(*EXTRAS,'InfantryGuardShoulderPanelReview','InfantryGuardSoleSurfaceReview','InfantryGuardEquipmentShellReview','InfantryGuardLegPanelReview','InfantryGuardLowerBodyReview')
SOURCES={'guard_leg_panel_sha256':'InfantryGuardLegPanelReview','guard_lower_body_sha256':'InfantryGuardLowerBodyReview','guard_studio_sha256':'BastionStudioAdapter','guard_shoulder_panel_sha256':'InfantryGuardShoulderPanelReview','guard_chest_panel_sha256':'InfantryGuardChestPanelReview','guard_pack_textile_sha256':'InfantryGuardPackTextileReview','guard_helmet_panel_sha256':'InfantryGuardHelmetPanelReview','guard_ear_panel_sha256':'InfantryGuardEarPanelReview','guard_visor_laminate_sha256':'InfantryGuardVisorLaminateReview'}
def audit(folder,bundle,source,source_root):
    root=Path(folder);bundle=Path(bundle)
    r=json.loads((root/'report.json').read_text());m=json.loads((root/'studio-version.json').read_text())
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest();inventory=inspect_guard_pack(data,STEMS)
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h and r['studio_base']==BASES[0],'source and actual package')
    for key,stem in SOURCES.items():
        require(identity(m[key],64) and r[key]==m[key] and hashlib.sha256((Path(source_root)/'scripts/ui'/(stem+'.gd')).read_bytes()).hexdigest()==m[key],'trusted source '+stem)
    require(len(r['rows'])==2,'layout count')
    files=set();results=[];total_scroll=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile) and row['package']=={'url':BASES[0]+'index.pck','sha256':h,'bytes':len(data)},'network/layout')
        camera=row['camera'];holder=row['holder'];frames=row['frames'];actor=camera['actor']
        require(camera['active'] is False and camera['yaw']==180 and camera['lod']==8 and resource(actor) and resource(camera['viewport']),'camera identity')
        require(len(frames)==5,'five real frames')
        base=frames[0]['detail'];other=frames[0]['independent'];old_body=frames[0]['lower_body']
        require(old_body['active'] is True and len(old_body['parts'])==5,'beveled prerequisite')
        base_keys=('shell_review','head_review','helmet_panel','ear_panel','visor_laminate','chest_panel','mask_studio_mode','mask_surface_review','armor_finish','pack_finish')
        check_independent({'lower_body_review':old_body,**{k:other[k] for k in base_keys}},actor)
        check_pack(other,actor);verify_panels(other['shoulder_panel'],True,actor)
        require(base['active'] is False,'initial state')
        images={};states={};last=None;serial=None;deltas=[]
        for i,f in enumerate(frames):
            active=i%2==1;name=f'{w}x{height}_{i}.png';p=root/name
            require(f['file']==name and name not in files and f['active'] is active and f['camera']==camera and f['independent']==other and f['triangles']==5496 and f['meshes']==67 and f['transparent']==0,'frame identity')
            fr=f['framing']
            require(fr['holder_normalized']==holder and fr['camera_size']==camera['size'] and fr['face_focus'] is False,'stable viewport')
            require(all(type(fr[k]) in (int,float) and math.isfinite(fr[k]) for k in ('width_ratio','height_ratio','center_x_ratio','center_y_ratio')),'finite framing')
            require(0<fr['width_ratio']<=1 and 0<fr['height_ratio']<=1 and abs(fr['center_x_ratio'])+fr['width_ratio']/2<=.55 and abs(fr['center_y_ratio'])+fr['height_ratio']/2<=.55,'model fits viewport')
            require(len(f['contacts'])==2 and all(q['visible'] is True and q['inside_grip'] is True and all(type(q[k]) in (int,float) and math.isfinite(q[k]) and 0<=q[k]<1e-5 for k in ('palm_error','wrist_error','elbow_error')) for q in f['contacts']),'physical contact tolerance')
            files.add(name);d=f['detail'];body=f['lower_body']
            require(d['active'] is active and d['actor']==actor and tuple(q['name'] for q in d['parts'])==NAMES and d['hardware']==base['hardware'] and len(d['hardware'])==3,'parts/hardware')
            require(all(q['visible'] is True and all(resource(q[k]) for k in ('id','mesh_id','material_id')) for q in d['hardware']),'fixed resource identity')
            if active in states:require(d==states[active],'warm resource drift')
            else:states[active]=d
            for j,(q,b) in enumerate(zip(d['parts'],base['parts'])):
                require(q['triangles']==44 and resource(q['mesh_id']) and resource(q['material_id']) and all(q[k] is active for k in ('normal_map','albedo_map','roughness_map')),'PBR resources')
                p0,p1=b['position'],q['position']
                require(len(p1)==3 and all(type(v) in (int,float) and math.isfinite(v) for v in p1) and p1[1:]==p0[1:],'position')
                if active:
                    require(q['mesh_id']!=b['mesh_id'] and q['material_id']!=b['material_id'],'distinct candidate')
                if active and j>=2:
                    require(.005<=q['shift']<=.035 and q['clearance']>=.01999 and q['overlap']>=.015 and abs(p1[0]-p0[0]-(-1 if j==2 else 1)*q['shift'])<1e-5,'pocket seating')
                else:require(q['shift']==q['clearance']==q['overlap']==0 and p1==p0,'unchanged transform')
                bp=[x for x in body['parts'] if x['name']==q['name']]
                require(len(bp)==1 and bp[0]['mesh_id']==q['mesh_id'] and bp[0]['material_id']==q['material_id'],'actual lower-body identity')
            require([x for x in body['parts'] if x['name']=='FaccionCinturon']==[x for x in old_body['parts'] if x['name']=='FaccionCinturon'],'belt preserved')
            if not active:require(body==old_body,'exact body restore')
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'PNG hash')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'PNG format');image=im.convert('RGBA')
            delta=0 if last is None else pixel_delta(last,image,holder)
            require(delta==f['changed'] and (delta>=16 if i else delta==0),'actual raster delta')
            if active in images:require(pixel_delta(images[active],image,holder)==0,'exact raster restoration')
            else:images[active]=image
            last=image;deltas.append(delta)
            if i:
                q=f['receipt'];require(native_serial(q,serial) and q['requested'] is active and q['active'] is active and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'actual click receipt');serial=q['serial']
            else:require(f['receipt'] is None and f['scrolls']==0,'initial receipt')
            require(type(f['scrolls']) is int and f['scrolls']>=0,'scroll count')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(x.get('trusted') is True and x.get('target')=='CANVAS' and x.get('kind')==kind for x in row['input'])>=14,'trusted pointer')
        if mobile:
            setup=row['scroll_setup'];require(not usable(setup['final']['visible'],w,height) and all(movement(x) for x in setup['moves']) and frames[1]['scrolls']>0 and any(x.get('trusted') is True and x.get('kind')=='touchmove' and x.get('target')=='CANVAS' for x in row['input']),'actual mobile reveal')
            total_scroll=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop setup')
        results.append({'width':w,'height':height,'deltas':deltas,'exact_returns':3})
    require(files=={p.name for p in root.glob('*.png')},'PNG inventory')
    traces=[json.loads(x) for x in (root/'mobile-scroll.jsonl').read_text().splitlines() if x.strip()]
    require(total_scroll>0 and sum(x.get('key')=='leg_panel' for x in traces)==total_scroll and all(movement(x) for x in traces),'mobile scroll evidence')
    return {'source_commit':source,'bundle_sha256':h,'source_checked':True,'bundle_checked':True,'frames':len(files),'rows':results,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--source-root',required=True)
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.source_root),indent=2))
