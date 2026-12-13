#!/usr/bin/env python3
"""Independent PNG, provenance and native pointer evidence gate."""
import hashlib,json,math,os,re
from pathlib import Path
from PIL import Image,ImageChops
p=Path('build/qa/guard-body-preset-webgl')
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
m=json.loads((p/'studio-version.json').read_text())
r=json.loads((p/'report.json').read_text())
assert m['source_commit']==r['source_commit']==os.environ['GITHUB_SHA']
assert m['bundle_sha256']==r['bundle_sha256']==digest(p/'index.pck')
assert m['guard_preset_replay_sha256']==digest(Path('tools/check_guard_body_preset_webgl.cjs'))
assert m['guard_preset_audit_sha256']==digest(Path(__file__))
assert [(x['width'],x['height'],x['mobile']) for x in r['rows']]==[(1280,720,False),(844,390,True)]
# Independent exact piece names and layer membership; do not trust the
# browser's baseline as the authority for its own inventory.
owners={'FaccionCinturon':1,'V2_CorazaPectoralHermetica':16,'V2_MochilaOrganica':32,
        'ReceptorFusil':8,'CulataFusil':8,'OpticaFusil':8,'V2_GuardamanosFusil':8}
for side in (-1,1):
    for stem,mask in [('Hombrera',2),('V2_Suela',4),('Rodillera',65),('BolsilloPierna',65),
                      ('V2_MusloTaper',128),('V2_PantorrillaTaper',128),('V3_IdentidadRodillaMapa',256),
                      ('V2_BotaMoldeada',512),('V2_PunteraProtegida',1024),
                      ('V2_MangaCerrada',2048),('V2_AntebrazoCerrado',2048)]:
        owners[f'{stem}_{side}']=mask
assert len(owners)==29
def resource_id(value):
    # Godot ObjectID is transported as a signed 64-bit decimal string.
    # RefCounted resources can have the high bit set (negative values).
    return (isinstance(value,str) and re.fullmatch(r'-?[1-9][0-9]{0,18}',value) is not None
            and -(1<<63)<=int(value)<(1<<63))
for key,file in {'guard_preset_sha256':'scripts/ui/InfantryGuardBodyPreset.gd',
                 'guard_arm_sha256':'scripts/ui/InfantryGuardArmTextileReview.gd',
                 'guard_studio_sha256':'scripts/ui/BastionStudioAdapter.gd',
                 'guard_pointer_replay_sha256':'tools/check_guard_lower_face_webgl.cjs'}.items():
    assert m[key]==digest(Path(file)),key
steps=['original','full','restored','arm','mixed_full','mixed_restored','final']
for row in r['rows']:
    w,h=row['width'],row['height']
    assert row['errors']==[]
    holder=row['holder']
    assert len(holder)==4 and all(math.isfinite(v) and 0<=v<=1 for v in holder)
    box=(math.ceil(holder[0]*w),math.ceil(holder[1]*h),math.floor(holder[2]*w),math.floor(holder[3]*h))
    assert box[0]<box[2] and box[1]<box[3]
    frames=row['frames']
    assert [x['name'] for x in frames]==steps
    assert [x['mask'] for x in frames]==[0,4095,0,2048,4095,2048,0]
    assert [x['preset_active'] for x in frames]==[False,True,False,False,True,False,False]
    assert [x['triangles'] for x in frames]==[5508,5720,5508,5508,5720,5508,5508]
    original=frames[0]['resources']['parts']
    assert len(original)==29 and len({x['name'] for x in original})==29
    assert {x['name']:x['owner_mask'] for x in original}==owners
    assert len({x['id'] for x in original})==29 and resource_id(row['owner'])
    serials={}
    pbr=2|4|8|16|32|64|128|512|2048
    images=[]
    for i,f in enumerate(frames):
        assert f['file']==f"{w}x{h}_{steps[i]}.png" and digest(p/f['file'])==f['sha256']
        with Image.open(p/f['file']) as im:
            assert im.format=='PNG' and im.size==(w,h)
            images.append(im.convert('RGBA').crop(box))
        delta=ImageChops.difference(images[0],images[-1]).split()
        d=delta[0]
        for ch in delta[1:]:d=ImageChops.lighter(d,ch)
        count=sum(d.histogram()[1:])
        assert count==f['changed']
        assert (count==0 if f['mask']==0 else count>=16)
        resources=f['resources']
        assert resources['actor']==row['owner'] and resources['mask']==f['mask'] and len(resources['parts'])==29
        ids=set()
        for actual,prior in zip(resources['parts'],original):
            assert all(actual[k]==prior[k] for k in ('name','owner_mask','id','color')) and actual['opaque'] is True
            assert all(resource_id(actual[k]) for k in ('id','mesh','material'))
            assert len(actual['maps'])==3 and all(x=='' or resource_id(x) for x in actual['maps'])
            assert type(actual['triangles']) is int and actual['triangles']>0
            ids.update(x for x in actual['maps'] if x)
            if not actual['owner_mask'] & f['mask']:assert actual==prior
            elif actual['owner_mask'] & f['mask'] & pbr:
                assert actual['material']!=prior['material'] and all(resource_id(x) for x in actual['maps']) and actual['normal_enabled'] is True
            else:assert actual['mesh']!=prior['mesh'] and actual['material']==prior['material'] and actual['maps']==prior['maps']
        assert len(ids)==resources['unique_textures']==(39 if f['mask']==4095 else 6 if f['mask']==2048 else 0)
        if i:
            q=f['receipt']
            assert q['actor']==row['owner'] and all(q[k] is True for k in ('accepted','same_actor','same_camera','same_viewport'))
            arm=i in (3,6)
            key='arm' if arm else 'preset'
            assert type(q['serial']) is int and q['serial']>0
            if key in serials:assert q['serial']==serials[key]+1
            serials[key]=q['serial']
            active=f['mask']==2048 if arm else f['preset_active']
            assert q['requested'] is active and q['active'] is active
            if not arm:assert q['before_mask']==frames[i-1]['mask'] and q['after_mask']==f['mask']
        else:assert f['receipt'] is None
    assert frames[1]['resources']==frames[4]['resources'] and frames[3]['resources']==frames[5]['resources']
    assert images[1].tobytes()==images[4].tobytes()
    assert images[3].tobytes()==images[5].tobytes()
    # A full body finish must visibly contribute beyond its arm-only layer.
    # Matching resource receipts alone cannot prove that those surfaces render.
    delta=ImageChops.difference(images[1],images[3]).split()
    d=delta[0]
    for ch in delta[1:]:d=ImageChops.lighter(d,ch)
    assert sum(d.histogram()[1:])>=16, 'full finish is not visibly distinct from arm-only'
    assert len(images[0].getcolors(1000000))>=32
    inp=row['input']
    assert sum(e['trusted'] and e['target']=='CANVAS' and e['kind']==('touchstart' if row['mobile'] else 'pointerdown') for e in inp)>=6
    if row['mobile']:assert any(e['trusted'] and e['target']=='CANVAS' and e['kind']=='touchmove' for e in inp)
print('PASS independent Guard preset raster and pointer audit')
