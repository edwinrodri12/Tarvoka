"""Verify archived M08 browser motion receipts against actual RGB pixels."""
import argparse
import hashlib
import io
import json
import math
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

BASE_ARCHIVE = '685fddd144331bb76c3a83123fcc8f402a1ee6353f207ad13eebd27079e94945'
IDENTITIES = {
    '1.6': ('e70670ae52d42825fde5681062b12f1cb4298f65', '5e705097d657b70fa86bf82bacd1ef8e8b892b550449d48f7f06d727f4d69615'),
    '1.7': ('831b5f5cbe76ad264207c85acc1069216d2fd7de', '902cefdeb2c3ad604c34b404b6ebb1bb86bca00e0d8ac564a5a593c12a9bb716'),
}
ART = 'scripts/ui/M08SurfaceDroneV1.gd'
HOST = 'scripts/ui/CampUnifiedStudioAdapterV1.gd'
PREFIX = 'm08-motion-observer/'
LAYOUTS = [(1280,720,966,False,'m08'), (844,390,530,True,'usv')]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def delta(a,b,viewport):
    require(a.mode == b.mode == 'RGB' and a.size == b.size, 'image shape')
    require(0 < viewport <= a.width and a.height > 45, 'viewport bounds')
    r,g,b = ImageChops.difference(a,b).crop((0,45,viewport,a.height)).split()
    return sum(ImageChops.lighter(ImageChops.lighter(r,g),b).histogram()[8:])


def audit(path, revision, digest):
    commit, art = IDENTITIES[revision]
    blob = Path(path).read_bytes()
    require(re.fullmatch(r'[0-9a-f]{64}',digest) and sha(blob)==digest,'archive SHA')
    if revision=='1.6':
        require(digest==BASE_ARCHIVE,'baseline archive identity')
    with zipfile.ZipFile(io.BytesIO(blob)) as z:
        require(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None,'ZIP CRC or duplicate')
        m=json.loads(z.read('m08-shared/studio-version.json'))
        r=json.loads(z.read(PREFIX+'receipt.json'))
        o=m['m08_motion_observer']
        require(m['source_commit']==r['source_commit']==commit and m['m08_polish_candidate']==revision,'checkout/revision identity')
        require(m['m08_sources_sha256'][ART]==art,'exact art')
        require(m['bundle_sha256']==r['bundle_sha256'] and re.fullmatch(r'[0-9a-f]{64}',m['bundle_sha256']),'declared bundle identity')
        require(o==r['observer'] and o['scope']=='isolated-qa-not-deployable' and o['negative_cases']==7 and m['status']=='isolated-motion-observer-not-deployed','observer scope')
        require(sha(z.read('m08-shared/host-original.gd.txt'))==o['original_sha256'] and sha(z.read('m08-shared/host-observed.gd.txt'))==o['instrumented_sha256']==m['m08_sources_sha256'][HOST],'host bytes')
        require(len(r['views'])==2,'layout count')
        result=[]
        checked=set()
        for v,(width,height,vw,touch,alias) in zip(r['views'],LAYOUTS):
            require(v['layout']==dict(width=width,height=height,vw=vw,touch=touch,alias=alias),'layout')
            require(v['passed'] is True and not v['errors'] and v['scanPassed'] is True,'browser result')
            initial=v['initial']
            def frame(name,meta):
                key=PREFIX+alias+'-'+name+'.png'
                require(key not in checked,'duplicate screenshot reference')
                checked.add(key)
                b=z.read(key)
                require(sha(b)==meta['png_sha256'],'PNG SHA '+key)
                with Image.open(io.BytesIO(b)) as image:
                    im=image.convert('RGBA')
                require(im.size==(width,height) and im.getchannel('A').getextrema()==(255,255),'opaque dimensions '+key)
                im=im.convert('RGB')
                require(sha(im.tobytes())==meta['rgb_sha256'],'RGB SHA '+key)
                return im
            def snapshot(q,action,playing,wake,serial,label):
                require(q['actor']==initial['actor'] and q['viewport']==initial['viewport'] and q['stage']==0,'actor or viewport replaced')
                require(q['action']==action and q['playing'] is playing and q['wake'] is wake and q['panel_processing'] is True,'native state')
                require(q['serial']==serial and (label is None or q['last']==label),'native signal serial')
                require(q['viewport_width']==vw and q['viewport_height']==height and math.isfinite(q['phase']),'native dimensions/phase')
            snapshot(initial,'idle',False,False,0,None)
            idle=frame('idle',v['idle']['first']);repeat=frame('idle-repeat',v['idle']['second'])
            drift=delta(idle,repeat,vw)
            require(drift==v['idle']['drift'] and drift<=100,'idle drift')
            seq=[('Navegar','move','move',True,True),('Detener','stop','idle',False,False),('Explorar','scan','scan',True,False),('Detener','scan-stop','idle',False,False)]
            require(len(v['actions'])==len(seq),'action inventory')
            values={}
            for serial,(a,(label,name,action,playing,wake)) in enumerate(zip(v['actions'],seq),1):
                require(a['label']==label and a['expectedAction']==action and a['playing'] is playing and a['wake'] is wake,'action identity')
                require(all(a[k] is True for k in ['trusted','ack','state','raster','pass']) and a['prior']['serial']==serial-1,'receipt flags')
                point=a['point'];kind='touchstart' if touch else 'mousedown'
                require(any(e['type']==kind and e['trusted'] is True and e['target']=='CANVAS' and abs(e['x']-point['x'])<=3 and abs(e['y']-point['y'])<=3 for e in a['input']),'trusted canvas input')
                require(len(a['frames'])==3,'sample count')
                counts=[];phases=set();last_frame=a['prior']['frame']
                for i,f in enumerate(a['frames']):
                    for q in [f['before'],f['after']]:
                        snapshot(q,action,playing,wake,serial,label)
                    require(f['before']['frame']>=last_frame and f['after']['frame']>=f['before']['frame'],'frame order')
                    last_frame=f['after']['frame'];phases.add(f['before']['phase'])
                    n=delta(idle,frame(name+'-'+str(i),f),vw)
                    require(n==f['changed_pixels'],'recomputed pixel count')
                    counts.append(n)
                if playing:
                    threshold=max(200,drift*4+100) if action=='move' else max(20,drift*4+10)
                    require(len(phases)>1 and sum(n>=threshold for n in counts)>=2,'motion not demonstrated')
                else:
                    require(all(n<=max(30,drift+20) for n in counts),'stop not restored')
                values[name]=counts
            result.append(dict(layout=alias,drift=drift,actions=values))
        require(checked=={n for n in z.namelist() if n.startswith(PREFIX) and n.endswith('.png')},'screenshot inventory')
    return dict(revision=revision,checkout=commit,declared_bundle_sha256=m['bundle_sha256'],verified_png=len(checked),views=result,scope='archived instrumented browser only; PCK bytes and hardware not verified here')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    p.add_argument('--revision',choices=IDENTITIES,default='1.6')
    p.add_argument('--archive-sha',default=BASE_ARCHIVE)
    a=p.parse_args()
    print(json.dumps(audit(a.archive,a.revision,a.archive_sha),indent=2))
