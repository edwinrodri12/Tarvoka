"""Audit material-only M03 changes using actual same-camera comparison ZIPs.

The output measures raster changes and bright-pixel counts, not an artistic
quality score. Both original archives and reference identities are required.
"""
import argparse
import json
from pathlib import Path
from review_m01_evidence import _smoke_rgb_samples
from review_m03_evidence import frame_inventory
from review_m03_cross_proof import action_rgb, action_delta, digest, commit, need, read_zip, sha

ART='scripts/ui/M03CorvetteV1.gd'
TEST='tests/test_m03_bastion_comparison.gd'
PREFIX='build/qa/m03-bastion/'
DETAILS=[f'detail/{model}_detail_{angle}.png' for model in ('bastion','corvette') for angle in range(3)]
RASTERS=set(DETAILS)|{f'{model}_{state}_{i}.png' for model in ('bastion','corvette','compact/corvette') for state in ('D0','D3','repaired') for i in range(3)}

def receipts(data):
    result={}
    for line in data.decode().splitlines():
        value,name=line.split(maxsplit=1)
        need(digest(value) and name not in result,'invalid or duplicate SHA receipt')
        result[name]=value
    return result

def open_proof(path,expected,revision):
    need(digest(expected) and sha(path.read_bytes())==expected,'comparison ZIP hash')
    archive=read_zip(path)
    hashes=receipts(archive['raster-sha256.txt'])
    need(set(hashes)=={PREFIX+name for name in RASTERS},'comparison raster inventory')
    need({name for name in archive if name.endswith('.png')}==RASTERS,'comparison PNG inventory')
    for name in RASTERS:
        data=archive[name]
        need(data[:8]==b'\x89PNG\r\n\x1a\n' and int.from_bytes(data[16:20],'big')==1000 and int.from_bytes(data[20:24],'big')==750,'comparison raster dimensions')
        need(sha(data)==hashes[PREFIX+name],'comparison PNG hash '+name)
    for model in ('bastion','corvette','compact/corvette'):
        for i in range(3):
            need(archive[f'{model}_D0_{i}.png']==archive[f'{model}_repaired_{i}.png'],'repair differs '+model)
    sources=receipts(archive['source-sha256.txt'])
    need(ART in sources and TEST in sources,'missing art/test identity')
    checkout=archive['checkout.txt'].decode().strip()
    need(commit(checkout),'comparison checkout identity')
    detail=json.loads(archive['detail/metrics.json'])
    metrics=json.loads(archive['metrics.json'])
    compact=json.loads(archive['compact/metrics.json'])
    key='M03_V'+revision
    need(set(detail)=={'Bastion_V25',key},'comparison detail revision')
    need(set(metrics)=={f'{m}_{s}' for m in ('Bastion_V25',key) for s in ('D0','D3','repaired')},'comparison metric inventory')
    need(set(compact)=={'D0','D3','repaired'},'compact metric inventory')
    for model in ('Bastion_V25',key):
        need(metrics[model+'_D0']==metrics[model+'_repaired'],'repair metrics differ')
        need(len(detail[model]['detail_frame'])==3,'camera frame inventory')
    need(compact['D0']==compact['repaired'],'compact repair metrics')
    return {'archive':archive,'sha256':expected,'revision':revision,'checkout':checkout,'sources':sources,'detail':detail,'metrics':metrics,'compact':compact,'key':key}

def pixel_stats(before,after):
    need(len(before)==len(after) and len(before)>0 and len(before)%3==0,'RGB buffer size')
    counts={'pixels':len(before)//3,'changed_over_3':0,'darkened_over_3':0,'brightened_over_3':0,'before_bright':{str(n):0 for n in (200,225,245)},'after_bright':{str(n):0 for n in (200,225,245)}}
    for i in range(0,len(before),3):
        a,b=before[i:i+3],after[i:i+3]
        # Integer weighted RGB luminance, not a physical luminance unit.
        x=54*a[0]+183*a[1]+19*a[2]
        y=54*b[0]+183*b[1]+19*b[2]
        if max(abs(a[k]-b[k]) for k in range(3))>3:
            counts['changed_over_3']+=1
            counts['darkened_over_3']+=int(x-y>3*256)
            counts['brightened_over_3']+=int(y-x>3*256)
        for threshold in (200,225,245):
            counts['before_bright'][str(threshold)]+=int(x>=threshold*256)
            counts['after_bright'][str(threshold)]+=int(y>=threshold*256)
    counts['bright_delta']={k:counts['after_bright'][k]-n for k,n in counts['before_bright'].items()}
    return counts

def radar_inventory_delta(before_revision,after_revision,same_art=False):
    # V1.38 creates exactly one isolated radar material and one cached UV mesh.
    # Do not generalize the exception to other revisions or same-art controls.
    return int(not same_art and (before_revision,after_revision)==('1.37','1.38'))

def verify_material_inventory(before,after,increment,message):
    if increment==0:
        need(before==after,message)
        return
    need(increment==1 and set(before)==set(after) and 'distinct_materials' in before,message)
    a,b=before['distinct_materials'],after['distinct_materials']
    need(type(a) is int and type(b) is int and a>0 and b==a+1,message)
    need({k:v for k,v in before.items() if k!='distinct_materials'}==
         {k:v for k,v in after.items() if k!='distinct_materials'},message)

def verify_native_radar_budget(before,after):
    need((before['revision'],after['revision'])==('1.37','1.38'),
         'radar native budget only applies to V1.37 -> V1.38')
    need(before['budgets']==after['budgets'] and before['silhouettes']==after['silhouettes'],
         'radar native triangle, silhouette or LOD budget changed')
    need(type(before['unique_resources']) is int and type(after['unique_resources']) is int
         and after['unique_resources']==before['unique_resources']+1,
         'radar cached mesh inventory must increase by exactly one')
    need(before['instances']==after['instances'],'radar instance inventory changed')

def compare(a,b,same_art=False):
    need({k:v for k,v in a['sources'].items() if k not in (ART,TEST)}=={k:v for k,v in b['sources'].items() if k not in (ART,TEST)},'reference dependency identity changed')
    need((a['sources'][ART]==b['sources'][ART])==same_art,'unexpected art identity')
    need(a['detail']['Bastion_V25']==b['detail']['Bastion_V25'],'reference camera or budget changed')
    increment=radar_inventory_delta(a['revision'],b['revision'],same_art)
    verify_material_inventory(a['detail'][a['key']],b['detail'][b['key']],increment,'M03 camera or material-only budget changed')
    for stage in ('D0','D3','repaired'):
        verify_material_inventory(a['compact'][stage],b['compact'][stage],increment,'compact material-only budget changed')
    for model in ('Bastion_V25','M03'):
        for stage in ('D0','D3','repaired'):
            ka=(a['key'] if model=='M03' else model)+'_'+stage
            kb=(b['key'] if model=='M03' else model)+'_'+stage
            verify_material_inventory(a['metrics'][ka],b['metrics'][kb],increment if model=='M03' else 0,'material-only inventory changed')
    # The actual unchanged control is Bastion under identical lighting.
    # Require exact decoded RGB, not just equal declared hashes.
    reference=[]
    angles=[]
    for i in range(3):
        name=f'detail/bastion_detail_{i}.png'
        old=action_rgb(a['archive'][name]);new=action_rgb(b['archive'][name])
        need(old==new,'unchanged Bastion reference differs; comparison inconclusive')
        reference.append(sha(old))
        name=f'detail/corvette_detail_{i}.png'
        old=action_rgb(a['archive'][name]);new=action_rgb(b['archive'][name])
        stats=pixel_stats(old,new)
        need(stats['changed_over_3']==action_delta(old,new),'independent pixel count disagrees')
        if same_art:
            need(old==new,'same-art reproduction differs')
        angles.append({'angle':i,'old_rgb_sha256':sha(old),'new_rgb_sha256':sha(new),**stats})
    if not same_art:
        need(any(x['changed_over_3'] for x in angles),'no visible material change')
    return {'mode':'same-art-control' if same_art else 'material-only-comparison','before':{k:a[k] for k in ('revision','checkout','sha256')},'after':{k:b[k] for k in ('revision','checkout','sha256')},'reference_rgb_sha256':reference,'angles':angles,'compact':b['compact']}

NATIVE_SIZE=(900,650)
FACTION_FRAMES=['clean.png',*[f'faction_{i}.png' for i in range(1,8)]]

EFFECT_FRAMES=('damage_1.png','damage_2.png','damage_3.png','move.png','attack.png','bullet.png','explosion.png','sink_half.png','sunk.png')

def native_png_dimensions(data):
    need(len(data)>=33 and data[:16]==b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR','native PNG header')
    need((int.from_bytes(data[16:20],'big'),int.from_bytes(data[20:24],'big'))==NATIVE_SIZE,'native PNG dimensions')

def verify_native_inventory(archive,hashes,revision):
    need(isinstance(hashes,dict) and set(hashes)==frame_inventory(revision)=={name for name in archive if name.endswith('.png')},'native PNG inventory')

def native_frame_rgb(name,data):
    native_png_dimensions(data)
    # A fully submerged native model must leave only its opaque background.
    # The browser decoder correctly rejects uniform *live* framebuffers.
    if name!='sunk.png':
        return action_rgb(data)
    pixels=_smoke_rgb_samples(data,step=1)
    need(len(pixels)==NATIVE_SIZE[0]*NATIVE_SIZE[1],'sunk raster size')
    background=pixels[0]
    need(all(pixel==background for pixel in pixels),'sunk framebuffer contains visible geometry')
    return bytes(background)*len(pixels)

def native_faction_inputs(path,expected,comparison,frame_names=FACTION_FRAMES):
    """Read the exact native receipt of the same authored comparison art."""
    need(digest(expected) and sha(path.read_bytes())==expected,'native ZIP hash')
    archive=read_zip(path)
    proof=json.loads(archive['native-proof.json'])
    need(proof['revision']==comparison['revision'] and commit(proof['checkout']) and proof['checkout']==archive['checkout.txt'].decode().strip(),'native revision or checkout')
    need(proof['schema']==1 and proof['states']==135 and proof['frames']==24,'native state inventory')
    sources=receipts(archive['source-sha256.txt'])
    need(sources==proof['source_sha256'] and sources[ART]==comparison['sources'][ART],'native comparison art identity')
    hashes=proof['png_sha256']
    verify_native_inventory(archive,hashes,proof['revision'])
    for name,value in hashes.items():
        raw=archive[name]
        need(digest(value) and sha(raw)==value and raw[:8]==b'\x89PNG\r\n\x1a\n','native PNG hash '+name)
        native_png_dimensions(raw)
    need(archive['clean.png']==archive['repaired.png'],'native repair differs')
    return proof,{name:native_frame_rgb(name,archive[name]) for name in frame_names}

def faction_region_stats(before_base,after_base,before_variant,after_variant):
    """Strict cosmetic-only policy: preserve faction contrast support.

    A cosmetic change is a >3 level RGB delta in the faction-zero model.
    Faction contrast is a >3 level RGB delta relative to faction zero in
    the same revision. Require the exact same contrast mask and no overlap
    with cosmetic-change pixels. Allow at most 0.1% (minimum one pixel) of
    the contrast area to differ in signed RGB contrast by >3 levels.
    This is a raster contract for material-only changes, not a universal
    color-design or accessibility score.
    """
    length=len(before_base)
    need(length>0 and length%3==0 and all(len(x)==length for x in (after_base,before_variant,after_variant)),'faction RGB buffer size')
    result={'before_contrast':0,'after_contrast':0,'contrast_mask_xor':0,'material_overlap':0,'contrast_delta_over_3':0}
    for i in range(0,length,3):
        old=tuple(before_variant[i+k]-before_base[i+k] for k in range(3))
        new=tuple(after_variant[i+k]-after_base[i+k] for k in range(3))
        om=max(map(abs,old))>3
        nm=max(map(abs,new))>3
        result['before_contrast']+=int(om)
        result['after_contrast']+=int(nm)
        result['contrast_mask_xor']+=int(om!=nm)
        if nm:
            result['material_overlap']+=int(any(abs(before_base[i+k]-after_base[i+k])>3 for k in range(3)))
        result['contrast_delta_over_3']+=int(any(abs(old[k]-new[k])>3 for k in range(3)))
    result['contrast_delta_limit']=max(1,result['before_contrast']//1000)
    need(result['before_contrast']>0,'missing faction contrast')
    need(result['contrast_mask_xor']==0,'faction contrast region changed')
    need(result['material_overlap']==0,'cosmetic material overlaps faction contrast')
    need(result['contrast_delta_over_3']<=result['contrast_delta_limit'],'faction signed contrast changed')
    return result

def effect_region_stats(before_base,after_base,before_effect,after_effect):
    """Compare native same-pose effect support, not effect color or quality.

    Each mask uses its own revision's clean reference and a >3 RGB delta.
    Integer arithmetic enforces a fixed 99% intersection/union lower bound.
    """
    length=len(before_base)
    need(length>0 and length%3==0 and all(len(x)==length for x in (after_base,before_effect,after_effect)),'effect RGB buffer size')
    old_count=new_count=intersection=union=0
    for i in range(0,length,3):
        old=any(abs(before_effect[i+k]-before_base[i+k])>3 for k in range(3))
        new=any(abs(after_effect[i+k]-after_base[i+k])>3 for k in range(3))
        old_count+=int(old)
        new_count+=int(new)
        intersection+=int(old and new)
        union+=int(old or new)
    need(old_count>0 and new_count>0,'missing visible effect')
    need(100*intersection>=99*union,'effect footprint changed')
    return {'before_pixels':old_count,'after_pixels':new_count,'intersection':intersection,'union':union,'xor':union-intersection,'iou':intersection/union}

def verify_native_factions(before_path,before_sha,after_path,after_sha,a,b,check_effects=False):
    frames=tuple(FACTION_FRAMES)+(EFFECT_FRAMES if check_effects else ())
    old,old_rgb=native_faction_inputs(before_path,before_sha,a,frames)
    new,new_rgb=native_faction_inputs(after_path,after_sha,b,frames)
    need(old['budgets']==new['budgets'],'native material-only geometry budget changed')
    need(old['unique_resources']==new['unique_resources'],'native material-only resource inventory changed')
    result={'before_checkout':old['checkout'],'after_checkout':new['checkout'],'before_sha256':before_sha,'after_sha256':after_sha,'frames':8,'faction_regions':[
        {'faction':i,**faction_region_stats(old_rgb['clean.png'],new_rgb['clean.png'],old_rgb[f'faction_{i}.png'],new_rgb[f'faction_{i}.png'])}
        for i in range(1,8)]}
    if check_effects:
        need(old['instances']==new['instances'],'native material-only instance count changed')
        need(old_rgb['sunk.png']==new_rgb['sunk.png'],'fully sunk raster changed')
        result['effect_footprints']={name:effect_region_stats(old_rgb['clean.png'],new_rgb['clean.png'],old_rgb[name],new_rgb[name]) for name in EFFECT_FRAMES}
    return result

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('before',type=Path)
    p.add_argument('after',type=Path)
    p.add_argument('--before-sha',required=True)
    p.add_argument('--after-sha',required=True)
    p.add_argument('--before-revision',required=True)
    p.add_argument('--after-revision',required=True)
    p.add_argument('--same-art',action='store_true')
    p.add_argument('--native-before',type=Path)
    p.add_argument('--native-after',type=Path)
    p.add_argument('--native-before-sha')
    p.add_argument('--native-after-sha')
    p.add_argument('--native-effect-parity',action='store_true',help='also require preserved native damage/action/sinking footprints for material-only edits')
    args=p.parse_args()
    native_args=(args.native_before,args.native_after,args.native_before_sha,args.native_after_sha)
    if any(native_args) and not all(native_args):
        p.error('all four native archive and SHA options are required together')
    if args.native_effect_parity and not all(native_args):
        p.error('--native-effect-parity requires all four native archive options')
    a=open_proof(args.before,args.before_sha,args.before_revision)
    b=open_proof(args.after,args.after_sha,args.after_revision)
    result=compare(a,b,args.same_art)
    if all(native_args):
        result['native_faction_parity']=verify_native_factions(args.native_before,args.native_before_sha,args.native_after,args.native_after_sha,a,b,args.native_effect_parity)
    print(json.dumps(result,sort_keys=True))
if __name__=='__main__':
    main()
