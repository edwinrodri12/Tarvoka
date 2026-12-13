"""Audit actual native Android Guard evidence; emulator, not physical device."""
import argparse,hashlib,json,math,re,statistics
from pathlib import Path
from PIL import Image,ImageChops
from review_guard_android_tactical import audit_tactical,static_png,exact_counts

STATES=('original','candidate','warm','restored','warm_again','arm','mixed_full','mixed_restored','final','terminal_attack','terminal_fallen','terminal_late','terminal_recovered')

def need(ok,message):
    if not ok:raise ValueError(message)

def exact_fields(value, expected):
    return isinstance(value,dict) and all(type(value.get(k)) is int and value[k]==v for k,v in expected.items())


def receipt_object(pairs):
    result={}
    for key,value in pairs:
        need(key not in result,'duplicate JSON receipt key '+key)
        result[key]=value
    return result


def changed(a,b):
    channels=ImageChops.difference(a,b).split()
    mask=channels[0]
    for ch in channels[1:]:mask=ImageChops.lighter(mask,ch)
    return sum(mask.histogram()[1:])

def file_sha256(path):
    digest=hashlib.sha256()
    with Path(path).open('rb') as stream:
        for block in iter(lambda: stream.read(1024*1024),b''):
            digest.update(block)
    return digest.hexdigest()

def audit(root,commit,apk):
    p=Path(root);runtime=p/'runtime'
    r=json.loads((runtime/'receipt.json').read_text(),object_pairs_hook=receipt_object)
    need(isinstance(r,dict),'Android receipt object')
    need(re.fullmatch(r'[0-9a-f]{40}',commit) and r['source_commit']==commit and r['platform']=='Android' and r['failures']==[],'actual Android source and no runtime errors')
    need(r['architecture'] in ('x86_64','x86_64-linux-android') and 'x86_64' in (p/'device_abis.txt').read_text().strip().split(',') and (p/'device_sdk.txt').read_text().strip()=='33','emulator architecture/API')
    need(exact_fields(r.get('engine'),{'major':4,'minor':3}) and isinstance(r.get('adapter'),str) and bool(r['adapter'].strip()),'native engine and GPU adapter')
    digest=file_sha256(apk)
    apk_fields=(p/'apk.sha256').read_text().split()
    need(bool(apk_fields) and apk_fields[0]==digest,'actual signed APK identity')
    need("package: name='com.edwinrodri12.tarvoka.guardvisualqa'" in (p/'badging.txt').read_text(),'isolated app identity')
    viewport=r['viewport']
    need(isinstance(viewport,list) and len(viewport)==2 and all(type(x) is int for x in viewport) and 300<=viewport[1]<viewport[0]<=4096,'native landscape viewport')
    rows=r['rows']
    need(isinstance(rows,list) and all(isinstance(x,dict) for x in rows) and exact_counts([x.get('faction') for x in rows],list(range(8))),'eight faction receipts')
    need(all(exact_fields(x,{'poses':36,'damage':5,'triangle_delta':212,'parts':29,'textures':39,'texture_bytes':1987895,'retained':0}) and type(x.get('tracked')) is int and x['tracked']>=39 and x.get('exact_mixed') is True and x.get('exact_warm') is True for x in rows),'complete native budget and pose proof')
    need(all(isinstance(x.get('terminal'),dict) and x['terminal'].get('passed') is True and type(x['terminal'].get('late_actions')) is int and x['terminal']['late_actions']==33 and x['terminal'].get('exact_raster') is True and x['terminal'].get('casing_absent') is True for x in rows),'terminal D4 proof in every faction')
    expected={f'f{i}_{k}.png' for i in range(8) for k in STATES}|{'eight_original.png','eight_candidate.png','eight_restored.png'}
    need({x.name for x in runtime.glob('*.png')}==expected,'exact image inventory')
    hashes={}
    faction_pixels={k:set() for k in ('original','candidate','arm','terminal_attack','terminal_fallen')}
    def load(name):
        file=runtime/name
        hashes[name]=file_sha256(file)
        with Image.open(file) as im:
            need(static_png(im) and list(im.size)==viewport,'actual viewport PNG')
            rgba=im.convert('RGBA')
            need(rgba.getcolors(32) is None,'nonblank rendered model '+name)
            return rgba
    # Retain at most three reference images and one comparison at a time.
    for i in range(8):
        a,b,arm=(load(f'f{i}_{k}.png') for k in ('original','candidate','arm'))
        for state,frame in zip(('original','candidate','arm'),(a,b,arm)):
            pixels=hashlib.sha256(frame.tobytes()).hexdigest()
            need(pixels not in faction_pixels[state],'duplicate faction raster '+state)
            faction_pixels[state].add(pixels)
        for first,second in ((a,b),(a,arm),(arm,b)):
            need(changed(first,second)>=16,'missing rendered layer contribution')
        for k,reference in (('restored',a),('final',a),('warm',b),('warm_again',b),('mixed_full',b),('mixed_restored',arm)):
            need(changed(load(f'f{i}_{k}.png'),reference)==0,'exact restoration '+k)
        del first,second,reference,frame,a,arm
        attack=load(f'f{i}_terminal_attack.png')
        need(changed(b,attack)>=16,'terminal living attack differs from idle')
        del b
        need(changed(attack,load(f'f{i}_terminal_recovered.png'))==0,'terminal explicit recovery raster')
        fallen=load(f'f{i}_terminal_fallen.png')
        need(changed(attack,fallen)>=16,'terminal visible fallen contribution')
        need(changed(fallen,load(f'f{i}_terminal_late.png'))==0,'terminal late attack changed fallen raster')
        for state,frame in (('terminal_attack',attack),('terminal_fallen',fallen)):
            pixels=hashlib.sha256(frame.tobytes()).hexdigest()
            need(pixels not in faction_pixels[state],'duplicate faction raster '+state)
            faction_pixels[state].add(pixels)
        del attack,fallen,frame
    a,b,c=(load(f'eight_{k}.png') for k in ('original','candidate','restored'))
    need(changed(a,b)>=16 and changed(a,c)==0,'eight actual actors rendered and exact returned')
    for state,frame in (('original',a),('candidate',b)):
        need(hashlib.sha256(frame.tobytes()).hexdigest() not in faction_pixels[state],'group aliases single actor '+state)
    g=r['group']
    need(exact_fields(g,{'actors':8,'tracked':sum(x['tracked'] for x in rows),'retained':0,'texture_bytes':15903160}) and g.get('exact_return') is True,'concurrent lifecycle')
    stats={}
    for key in ('base_frame_ms','candidate_frame_ms'):
        v=g[key]
        need(isinstance(v,list) and len(v)==30 and all(type(x) in (int,float) and math.isfinite(x) and x>0 for x in v),'native frame timings')
        s=sorted(v)
        stats[key]={'samples':len(v),'median_ms':statistics.median(v),'p95_ms':s[math.ceil(.95*len(s))-1],'maximum_ms':max(v)}
    with Image.open(p/'device-screen.png') as im:
        need(static_png(im) and im.width>im.height,'ADB device screenshot')
        im.verify()
    with Image.open(p/'device-screen.png') as im:
        need(im.convert('RGBA').getcolors(32) is None,'ADB device screenshot blank')
    need(set(hashes)==expected,'complete independently decoded inventory')
    tactical=audit_tactical(runtime/'tactical',r.get('tactical'),viewport)
    return {'source_commit':commit,'apk_sha256':digest,'frames':len(expected)+tactical['frames'],'art_frames':len(expected),'tactical':tactical,'distinct_faction_rasters':{k:len(v) for k,v in faction_pixels.items()},'terminal_late_actions':sum(x['terminal']['late_actions'] for x in rows),'terminal_exact_raster_pairs':16,'exact_warm_returns':8,'exact_partial_returns':8,'exact_original_returns':9,'adapter':r['adapter'],'viewport':viewport,'rows':rows,'group':{k:v for k,v in g.items() if not k.endswith('_frame_ms')},'frame_wall_time':stats,'hashes':hashes,'scope':r['scope']}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('root');p.add_argument('--commit',required=True);p.add_argument('--apk',required=True)
    a=p.parse_args();print(json.dumps(audit(a.root,a.commit,a.apk),indent=2))
