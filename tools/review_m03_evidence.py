"""Independent M03 art proof: actual opaque samples, source identity and measured budgets.
No claim of artistic approval, tactical integration or physical Android performance.
"""
import argparse
import hashlib
import itertools
import json
import re
from pathlib import Path
from review_m01_evidence import _smoke_rgb_samples

VIEWS = tuple(f'view_{i}.png' for i in range(4))
FACTIONS = tuple(f'faction_{i}.png' for i in range(1,8))
ACTIONS = ('move.png','attack.png','bullet.png','explosion.png',
           'damage_1.png','damage_2.png','damage_3.png','sink_half.png')
FRAMES = set(VIEWS + FACTIONS + ACTIONS + ('clean.png','sunk.png','repaired.png'))
INSPECTIONS = ('inspection_front.png','inspection_aft.png')

def frame_inventory(revision):
    need(revision in ('1.0','1.1','1.2','1.3','1.4','1.5','1.6','1.7','1.8','1.9','1.10','1.11','1.12','1.13','1.14','1.15','1.16','1.17','1.18','1.19','1.21','1.22','1.23','1.24','1.25','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39'), 'unsupported evidence revision')
    return FRAMES | (set(INSPECTIONS) if revision in ('1.2','1.3','1.4','1.5','1.6','1.7','1.8','1.9','1.10','1.11','1.12','1.13','1.14','1.15','1.16','1.17','1.18','1.19','1.21','1.22','1.23','1.24','1.25','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39') else set())
SOURCES = ('scripts/ui/M03CorvetteV1.gd','tests/test_m03_corvette_v1.gd')
FIELDS = ('allocated_meshes','allocated_triangles','visible_meshes','visible_triangles')

def need(ok, message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def difference(a, b):
    need(len(a)==len(b) and bool(a), 'incompatible raster samples')
    return sum(sum(abs(x-y) for x,y in zip(p,q))>=13 for p,q in zip(a,b))

def budget(report, revision):
    need(isinstance(report,dict) and report.get('revision')==revision, 'workload revision mismatch')
    rows=report.get('states')
    need(isinstance(rows,list) and len(rows)==135, 'expected 135 workload states')
    keys={(f,l,d) for f in range(-1,8) for l in (6,8,13) for d in range(5)}
    index={}
    for row in rows:
        need(isinstance(row,dict) and all(type(row.get(k)) is int for k in ('faction','lod','damage',*FIELDS)), 'invalid workload row')
        key=(row['faction'],row['lod'],row['damage'])
        need(key in keys and key not in index, 'duplicate or unexpected workload key')
        am,at,vm,vt=(row[k] for k in FIELDS)
        ceiling=6500 if revision in ('1.6','1.7','1.8','1.9','1.10','1.11','1.12','1.13','1.14','1.15','1.16','1.17','1.18','1.19','1.21','1.22','1.23','1.24','1.25','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39') and key[1]==13 else 4500
        need(0<am and 0<at<ceiling and 0<=vm<=am and 0<=vt<=at, 'geometry budget invalid')
        if revision in ('1.6','1.7','1.8','1.9','1.10','1.11','1.12','1.13','1.14','1.15','1.16','1.17','1.18','1.19','1.21','1.22','1.23','1.24','1.25','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39') and key[1] in (6,8):
            need(at=={6:1332,8:1532}[key[1]], 'V1.6–V1.39 tactical budget changed')
        need((vm==vt==0) if key[2]==4 else (vm>0 and vt>0), 'live/sunk budget invalid')
        index[key]=(am,at,vm,vt)
    need(set(index)==keys, 'missing workload key')
    budgets={}
    for lod in (6,8,13):
        canonical=[index[-1,lod,d] for d in range(5)]
        need(all(index[f,lod,d]==canonical[d] for f in range(8) for d in range(5)), 'faction geometry drift')
        need(all(x[:2]==canonical[0][:2] for x in canonical), 'damage allocates geometry')
        need(all(canonical[i][3]<canonical[i+1][3] for i in range(3)), 'damage geometry not progressive')
        budgets[str(lod)]={'allocated_meshes':canonical[0][0],'allocated_triangles':canonical[0][1],
                          'visible_triangles_D0_D4':[x[3] for x in canonical]}
    need(budgets['6']['allocated_triangles']<budgets['8']['allocated_triangles']<budgets['13']['allocated_triangles'], 'LOD budget ordering')
    unique,instances=report.get('unique_resources'),report.get('instances')
    need(type(unique) is int and type(instances) is int and instances==9*sum(v['allocated_meshes'] for v in budgets.values()) and 0<unique*3<instances, 'mesh cache identity or reuse')
    return budgets

def source_receipt(root, checkout, art, test):
    need(bool(re.fullmatch('[a-f0-9]{40}', checkout)), 'invalid checkout SHA')
    need((root/'checkout.txt').read_text().strip()==checkout, 'checkout mismatch')
    actual={}
    for line in (root/'source-sha256.txt').read_text().splitlines():
        m=re.fullmatch(r'([a-f0-9]{64})  ([A-Za-z0-9_./-]+)',line)
        need(m is not None and m[2] not in actual,'invalid source receipt')
        actual[m[2]]=m[1]
    expected={p:sha(Path(v).read_bytes()) for p,v in zip(SOURCES,(art,test))}
    need(actual==expected,'source hash mismatch')
    return actual

def audit(root, revision, checkout, art, test):
    root=Path(root)
    need(bool(re.fullmatch(r'\d+\.\d+',revision)), 'invalid revision')
    identity=source_receipt(root,checkout,art,test)
    need(re.findall(rb'root\.set_meta\("m03_art_revision","([0-9.]+)"\)',Path(art).read_bytes())==[revision.encode()], 'art revision mismatch')
    log=(root/'native.log').read_text()
    expected=frame_inventory(revision)
    need(f'PASS M03 V{revision}: 27 variants, 135 states, {len(expected)} actual native renders' in log,'native success marker missing')
    need(not re.search(r'(?im)^\s*(?:ERROR:|SCRIPT ERROR:|Parse Error:|FAIL\b)',log),'native log failed')
    need({p.name for p in root.glob('*.png')}==expected,'unexpected native PNG inventory')
    hashes,samples={},{}
    for name in sorted(expected):
        data=(root/name).read_bytes()
        hashes[name]=sha(data)
        samples[name]=_smoke_rgb_samples(data,step=2)
    clean=samples['clean.png']
    sunk=samples['sunk.png']
    background=sunk[0]
    need(all(p==background for p in sunk),'sunk framebuffer not empty')
    silhouettes={}
    for name,pixels in samples.items():
        need(len(pixels)==450*325,'unexpected sample dimensions')
        foreground=[]
        for index,pixel in enumerate(pixels):
            if sum(abs(a-b) for a,b in zip(pixel,background))>=13:
                foreground.append(index)
        if name=='sunk.png':
            need(not foreground,'sunk framebuffer has geometry')
            silhouettes[name]=None
            continue
        need(0.03<=len(foreground)/len(pixels)<=0.65,'empty or oversized raster: '+name)
        xs=[p%450 for p in foreground]
        ys=[p//450 for p in foreground]
        box=[min(xs),min(ys),max(xs),max(ys)]
        need(box[0]>=4 and box[1]>=4 and box[2]<446 and box[3]<321,'clipped raster: '+name)
        silhouettes[name]={'foreground':len(foreground),'bounds':box}
    changed={name:difference(clean,samples[name]) for name in ACTIONS+FACTIONS+('sunk.png','repaired.png')}
    need(all(changed[name]>8 for name in ACTIONS+FACTIONS+('sunk.png',)),'missing real action, damage or faction change')
    need(changed['repaired.png']==0,'repair differs from healthy raster')
    need(difference(samples['bullet.png'],samples['explosion.png'])>8,'identical impact raster')
    for names in (VIEWS,('damage_1.png','damage_2.png','damage_3.png'),('clean.png',)+FACTIONS):
        for a,b in itertools.combinations(names,2):
            need(difference(samples[a],samples[b])>8,'duplicate decoded raster: '+a+' and '+b)
    if revision in ('1.2','1.3','1.4','1.5','1.6','1.7','1.8','1.9','1.10','1.11','1.12','1.13','1.14','1.15','1.16','1.17','1.18','1.19','1.21','1.22','1.23','1.24','1.25','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39'):
        need(difference(samples[INSPECTIONS[0]],samples[INSPECTIONS[1]])>8,'duplicate inspection raster')
        for name in INSPECTIONS:
            need(difference(clean,samples[name])>8,'inspection raster unchanged')
    workload_bytes=(root/'workload.json').read_bytes()
    report=json.loads(workload_bytes)
    budgets=budget(report,revision)
    return {'schema':1,'revision':revision,'checkout':checkout,'source_sha256':identity,
            'states':135,'workload_sha256':sha(workload_bytes),'frames':len(hashes),
            'png_sha256':hashes,'changed_samples':changed,'silhouettes':silhouettes,
            'budgets':budgets,'unique_resources':report['unique_resources'],'instances':report['instances']}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root',type=Path)
    parser.add_argument('--revision',required=True)
    parser.add_argument('--checkout',required=True)
    parser.add_argument('--art',required=True,type=Path)
    parser.add_argument('--test',required=True,type=Path)
    parser.add_argument('--verify',action='store_true')
    args=parser.parse_args()
    result=audit(args.root,args.revision,args.checkout,args.art,args.test)
    target=args.root/'native-proof.json'
    if args.verify:
        need(json.loads(target.read_text())==result,'native proof mismatch')
    else:
        target.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS independent M03 native proof:',json.dumps({k:result[k] for k in ('revision','states','frames','budgets','unique_resources','instances','changed_samples')},sort_keys=True))

if __name__=='__main__':
    main()
