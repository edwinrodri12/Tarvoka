"""Audit material-only M03 changes using actual same-camera comparison ZIPs.

The output measures raster changes and bright-pixel counts, not an artistic
quality score. Both original archives and reference identities are required.
"""
import argparse
import json
from pathlib import Path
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

def compare(a,b,same_art=False):
    need({k:v for k,v in a['sources'].items() if k not in (ART,TEST)}=={k:v for k,v in b['sources'].items() if k not in (ART,TEST)},'reference dependency identity changed')
    need((a['sources'][ART]==b['sources'][ART])==same_art,'unexpected art identity')
    need(a['detail']['Bastion_V25']==b['detail']['Bastion_V25'],'reference camera or budget changed')
    need(a['detail'][a['key']]==b['detail'][b['key']],'M03 camera or material-only budget changed')
    need(a['compact']==b['compact'],'compact material-only budget changed')
    for model in ('Bastion_V25','M03'):
        for stage in ('D0','D3','repaired'):
            ka=(a['key'] if model=='M03' else model)+'_'+stage
            kb=(b['key'] if model=='M03' else model)+'_'+stage
            need(a['metrics'][ka]==b['metrics'][kb],'material-only inventory changed')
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

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('before',type=Path)
    p.add_argument('after',type=Path)
    p.add_argument('--before-sha',required=True)
    p.add_argument('--after-sha',required=True)
    p.add_argument('--before-revision',required=True)
    p.add_argument('--after-revision',required=True)
    p.add_argument('--same-art',action='store_true')
    args=p.parse_args()
    a=open_proof(args.before,args.before_sha,args.before_revision)
    b=open_proof(args.after,args.after_sha,args.after_revision)
    print(json.dumps(compare(a,b,args.same_art),sort_keys=True))
if __name__=='__main__':
    main()
