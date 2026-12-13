"""Audit actual native Android Guard evidence; emulator, not physical device."""
import argparse,hashlib,json,math,statistics
from pathlib import Path
from PIL import Image
def need(x,m):
    if not x:raise ValueError(m)
def audit(root,commit,apk):
    p=Path(root); runtime=p/'runtime'
    r=json.loads((runtime/'receipt.json').read_text())
    need(len(commit)==40 and r['source_commit']==commit and r['platform']=='Android' and r['failures']==[],'actual Android source and no runtime errors')
    need(r['architecture'] in ('x86_64','x86_64-linux-android') and 'x86_64' in (p/'device_abis.txt').read_text() and (p/'device_sdk.txt').read_text().strip()=='33','emulator architecture/API')
    need(r['engine']['major']==4 and r['engine']['minor']==3 and r['adapter'],'native engine and GPU adapter')
    digest=hashlib.sha256(Path(apk).read_bytes()).hexdigest()
    need((p/'apk.sha256').read_text().split()[0]==digest,'actual signed APK identity')
    need("com.edwinrodri12.tarvoka.guardvisualqa" in (p/'badging.txt').read_text(),'isolated app identity')
    rows=r['rows']
    need([x['faction'] for x in rows]==list(range(8)),'eight faction receipts')
    need(all(x['poses']==36 and x['damage']==5 and x['triangle_delta']==52 and x['tracked']==72 and x['textures']==33 and x['texture_bytes']==1682065 and x['retained']==0 and x['exact_warm'] is True for x in rows),'complete native budget and pose proof')
    expected={f'f{i}_{k}.png' for i in range(8) for k in ('original','candidate','warm','restored','warm_again')}|{'eight_original.png','eight_candidate.png','eight_restored.png'}
    need({x.name for x in runtime.glob('*.png')}==expected,'exact image inventory')
    images={};hashes={}
    for name in sorted(expected):
        file=runtime/name
        hashes[name]=hashlib.sha256(file.read_bytes()).hexdigest()
        with Image.open(file) as im:
            need(im.format=='PNG' and list(im.size)==r['viewport'],'actual viewport PNG')
            rgb=im.convert('RGBA')
            need(len(rgb.getcolors(rgb.width*rgb.height))>32,'nonblank rendered model '+name)
            images[name]=rgb.tobytes()
    for i in range(8):
        need(images[f'f{i}_original.png']!=images[f'f{i}_candidate.png'] and images[f'f{i}_warm.png']==images[f'f{i}_warm_again.png'] and images[f'f{i}_warm.png']!=images[f'f{i}_restored.png'],'real material change and warm exact return')
    need(images['eight_original.png']!=images['eight_candidate.png'] and images['eight_original.png']==images['eight_restored.png'],'eight actual actors rendered and exact returned')
    g=r['group']
    need(g['actors']==8 and g['tracked']==576 and g['retained']==0 and g['texture_bytes']==13456520 and g['exact_return'] is True,'concurrent lifecycle')
    stats={}
    for key in ('base_frame_ms','candidate_frame_ms'):
        v=g[key]
        need(len(v)==30 and all(type(x) in (int,float) and math.isfinite(x) and x>0 for x in v),'native frame timings')
        s=sorted(v)
        stats[key]={'samples':len(v),'median_ms':statistics.median(v),'p95_ms':s[math.ceil(.95*len(s))-1],'maximum_ms':max(v)}
    with Image.open(p/'device-screen.png') as im:need(im.format=='PNG' and im.width>im.height,'ADB device screenshot')
    return {'source_commit':commit,'apk_sha256':digest,'frames':len(expected),'exact_warm_returns':9,'adapter':r['adapter'],'viewport':r['viewport'],'rows':rows,'group':{k:v for k,v in g.items() if not k.endswith('_frame_ms')},'frame_wall_time':stats,'hashes':hashes,'scope':r['scope']}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('root');p.add_argument('--commit',required=True);p.add_argument('--apk',required=True)
    a=p.parse_args();print(json.dumps(audit(a.root,a.commit,a.apk),indent=2))
