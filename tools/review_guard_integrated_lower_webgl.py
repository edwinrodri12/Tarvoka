"""Independent proof of the eight real lower-body combinations and warm returns."""
import argparse,hashlib,json,math
from pathlib import Path
from PIL import Image
from review_guard_mask_studio_modes import require,resource,pixel_delta,inspect_guard_pack,BASES
from review_guard_visor_laminate_webgl import identity,movement,usable
from review_guard_leg_panel_webgl import SOURCES,STEMS
KEYS=('leg_panel','uniform_textile','knee_badge')
STATES=(0,1,3,2,6,7,5,4,0,4,5,7,6,2,3,1,0)
NAMES=(('Rodillera_-1','Rodillera_1','BolsilloPierna_-1','BolsilloPierna_1'),('V2_MusloTaper_-1','V2_MusloTaper_1','V2_PantorrillaTaper_-1','V2_PantorrillaTaper_1'),('V3_IdentidadRodillaMapa_-1','V3_IdentidadRodillaMapa_1'))
SOURCES={**SOURCES,'guard_uniform_textile_sha256':'InfantryGuardUniformTextileReview','guard_knee_badge_sha256':'InfantryGuardKneeBadgeReview'}
STEMS=(*STEMS,'InfantryGuardUniformTextileReview','InfantryGuardKneeBadgeReview')
def audit(folder,bundle,source,root):
    folder=Path(folder);bundle=Path(bundle);root=Path(root)
    r=json.loads((folder/'report.json').read_text());m=json.loads((folder/'studio-version.json').read_text())
    data=bundle.read_bytes();h=hashlib.sha256(data).hexdigest()
    require(identity(source,40) and r['source_commit']==m['source_commit']==source and r['bundle_sha256']==m['bundle_sha256']==h and r['studio_base']==BASES[0],'exact package identity')
    inventory=inspect_guard_pack(data,STEMS)
    for key,stem in SOURCES.items():
        require(identity(m[key],64) and r[key]==m[key] and hashlib.sha256((root/'scripts/ui'/(stem+'.gd')).read_bytes()).hexdigest()==m[key],'trusted source '+stem)
    require(len(r['rows'])==2,'layouts');files=set();summaries=[];scrolls=0
    for row,(w,height,mobile) in zip(r['rows'],((1280,720,False),(844,390,True))):
        require((row['width'],row['height'],row['mobile'])==(w,height,mobile) and row['package']=={'url':BASES[0]+'index.pck','sha256':h,'bytes':len(data)},'network')
        camera=row['camera'];holder=row['holder'];frames=row['frames'];actor=camera['actor']
        require(camera['active'] is False and camera['yaw']==180 and camera['lod']==8 and resource(actor) and resource(camera['viewport']),'camera')
        require(len(frames)==len(STATES),'frame count')
        saved={};images={};last=None;serial={};base=frames[0]['detail'];other=frames[0]['independent'];returns=0
        for i,(f,state) in enumerate(zip(frames,STATES)):
            name=f'{w}x{height}_{i}.png';p=folder/name
            require(f['file']==name and name not in files and f['state']==state and f['camera']==camera and f['independent']==other and f['triangles']==5496 and f['meshes']==67 and f['transparent']==0,'frame identity')
            files.add(name)
            for j,key in enumerate(KEYS):
                d=f['detail'][key];on=bool(state&(1<<j));parts=d['parts'];slot=(key,on)
                require(d['active'] is on and d['actor']==actor and tuple(q['name'] for q in parts)==NAMES[j],'layer identity')
                if slot in saved:require(parts==saved[slot],'resource drift')
                else:saved[slot]=parts
                for q,b in zip(parts,base[key]['parts']):
                    require(q['triangles']==(72 if j==1 else 44) and resource(q['mesh_id']) and resource(q['material_id']) and all(q[k] is (on and j!=2) for k in ('normal_map','albedo_map','roughness_map')),'actual geometry and PBR')
                    if on:
                        require(q['mesh_id']!=b['mesh_id'],'candidate mesh')
                        if j==2:require(q['material_id']==b['material_id'] and q['color']==b['color'] and q['size'][:2]==b['size'][:2] and abs(q['size'][2]/b['size'][2]-.55)<1e-5,'same faction color, thin badge')
                        else:require(q['material_id']!=b['material_id'],'candidate material')
                    if j==0 and q['name'].startswith('Bolsillo') and on:require(.005<=q['shift']<=.035 and q['clearance']>=.01999 and q['overlap']>=.015,'seated pocket')
            for j,q in enumerate(f['detail']['knee_badge']['parts']):
                b=f['detail']['leg_panel']['hardware'][j+1]
                require(all(q[k]==b[k] for k in ('id','mesh_id','material_id')) and b['visible'] is True,'live badge dependency')
            require(hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],'PNG digest')
            with Image.open(p) as im:
                require(im.format=='PNG' and im.size==(w,height),'PNG format');image=im.convert('RGBA')
            delta=0 if last is None else pixel_delta(last,image,holder)
            require(delta==f['changed'] and (delta>=16 if i else delta==0),'real raster delta')
            if state in images:require(pixel_delta(images[state],image,holder)==0,'exact warm raster');returns+=1
            else:images[state]=image
            last=image
            if i:
                bit=state^STATES[i-1];key=KEYS[bit.bit_length()-1];q=f['receipt'];on=bool(state&bit)
                require(f['key']==key and type(q['serial']) is int and q['serial']==serial.get(key,0)+1 and q['requested'] is on and q['active'] is on and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport')),'native callback')
                serial[key]=q['serial']
            else:require(f['receipt'] is None,'initial')
            require(type(f['scrolls']) is int and f['scrolls']>=0,'scroll count')
        require(len(images)==8 and returns==9,'all combinations')
        kind='touchstart' if mobile else 'pointerdown'
        require(sum(x.get('trusted') is True and x.get('target')=='CANVAS' and x.get('kind')==kind for x in row['input'])>=26,'trusted inputs')
        if mobile:
            setup=row['scroll_setup']
            require(not usable(setup['final']['visible'],w,height) and all(movement(x) for x in setup['moves']) and frames[1]['scrolls']>0,'real clipped touch reveal')
            scrolls=sum(f['scrolls'] for f in frames)
        else:require(row['scroll_setup'] is None,'desktop')
        summaries.append({'width':w,'height':height,'states':len(images),'exact_returns':returns})
    require(files=={p.name for p in folder.glob('*.png')},'exact PNG inventory')
    traces=[json.loads(l) for l in (folder/'mobile-scroll.jsonl').read_text().splitlines() if l.strip()]
    require(scrolls>0 and sum(t.get('key') in KEYS for t in traces)==scrolls and all(movement(t) for t in traces),'mobile scroll records')
    return {'source_commit':source,'source_checked':True,'bundle_checked':True,'frames':len(files),'rows':summaries,'packed_scripts':inventory}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('folder');p.add_argument('--bundle',required=True);p.add_argument('--commit',required=True);p.add_argument('--source-root',required=True)
    a=p.parse_args();print(json.dumps(audit(a.folder,a.bundle,a.commit,a.source_root),indent=2))
