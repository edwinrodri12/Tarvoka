"""Verify actual archived M03 touch receipts, not just JS success flags."""
import argparse
import json
import math
from pathlib import Path
from review_m03_cross_proof import (
    ACTION_FILES, ACTION_SEQUENCE, action_rgb, action_delta, commit, digest,
    need, read_zip, sha, verify_bundle,
)

LABELS=set(ACTION_SEQUENCE)
FRAMES=ACTION_FILES|{'scrolled'}
WIDTH,HEIGHT=844,390
WORLD=530

def numeric(x):
    return type(x) in (int,float) and math.isfinite(x)

def trusted(event):
    need(isinstance(event,dict) and event.get('trusted') is True and event.get('target')=='CANVAS','untrusted or noncanvas touch')
    need(all(numeric(event.get(k)) for k in ('x','y')) and WORLD<=event['x']<WIDTH and 0<=event['y']<HEIGHT,'touch outside mobile sidebar')

def verify_inputs(report):
    events=report['events']
    need(isinstance(events,list) and [e.get('button') for e in events]==ACTION_SEQUENCE,'wrong actual button sequence')
    need([e.get('serial') for e in events]==list(range(1,len(ACTION_SEQUENCE)+1)) and all(type(e['serial']) is int for e in events),'nonconsecutive native button serials')
    for i,key in [(0,'wake'),(2,'flash'),(4,'bullet'),(6,'wave'),(8,'sinking')]:
        need(events[i].get('seen')==key,'missing native effect observation')
    scroll=report['scroll']
    before,after=scroll['before'],scroll['after']
    need(set(before)==set(after)==LABELS,'incomplete actual button layout')
    shifts=[]
    for k in LABELS:
        a,b=before[k],after[k]
        for layout in (a,b):
            need(all(numeric(layout.get(p)) for p in ('x','y','height')) and layout['height']>=44 and WORLD/WIDTH<=layout['x']<1 and type(layout.get('visible')) is bool,'invalid touch target geometry')
        need(b['visible'] is True and 0<b['y']<1,'action still clipped after scrolling')
        need(abs(a['x']-b['x'])<.001 and a['height']==b['height'],'sidebar layout changed unexpectedly')
        shifts.append((a['y']-b['y'])*HEIGHT)
    need(before['NAVEGAR']['visible'] is True and before['DETENER']['visible'] is True and before['REPARAR']['visible'] is False,'initial fold contract')
    need(min(shifts)>39 and max(shifts)-min(shifts)<.1,'sidebar did not move uniformly')
    drag=scroll['touch']
    need(isinstance(drag,list) and len(drag)>=4 and drag[0].get('type')=='touchstart' and drag[-1].get('type')=='touchend' and all(e.get('type')=='touchmove' for e in drag[1:-1]),'missing genuine scroll drag')
    for e in drag:
        trusted(e)
        need(e['x']>=WIDTH-12,'drag did not hit actual scrollbar')
    need(drag[-1]['y']-drag[0]['y']>=60 and all(b['y']>=a['y'] for a,b in zip(drag,drag[1:])),'scroll drag distance or direction')
    for i,event in enumerate(events):
        button=(before if i<2 else after)[event['button']]
        need(button['visible'] is True and numeric(event.get('x')) and numeric(event.get('y')) and abs(event['x']-WIDTH*button['x'])<=1 and abs(event['y']-HEIGHT*button['y'])<=1,'tap not centered on actual native button')
        touches=event['touch']
        need(isinstance(touches,list) and [e.get('type') for e in touches]==['touchstart','touchend'],'tap is not a complete trusted touch')
        for e in touches:
            trusted(e)
            need(abs(e['x']-event['x'])<=1 and abs(e['y']-event['y'])<=1,'touch receipt coordinate mismatch')
    expected=[e for button in events[:2] for e in button['touch']]+drag+[e for button in events[2:] for e in button['touch']]
    need(report['all_touch']==expected,'touch stream does not match actual input order')
    return {'taps':len(events),'buttons':len(LABELS),'trusted_events':len(expected),'drag_events':len(drag),'scroll_pixels':round(min(shifts),3)}

def verify_frames(archive,report):
    frames=report['frames']
    need(set(frames)==FRAMES and set(archive)=={name+'.png' for name in FRAMES}|{'report.json'},'wrong mobile raster inventory')
    rgb={}
    for name,record in frames.items():
        file=name+'.png'
        need(record.get('file')==file and file in archive,'mobile raster name mismatch')
        data=archive[file]
        need(data[:8]==b'\x89PNG\r\n\x1a\n' and int.from_bytes(data[16:20],'big')==WORLD and int.from_bytes(data[20:24],'big')==HEIGHT-48,'mobile raster dimensions')
        need(sha(data)==record.get('png_sha256'),'mobile PNG hash')
        rgb[name]=action_rgb(data)
        need(sha(rgb[name])==record.get('rgb_sha256'),'mobile RGB hash')
    deltas={name:action_delta(rgb['healthy'],pixels) for name,pixels in rgb.items()}
    need(all(type(frames[k].get('changed_pixels')) is int and frames[k]['changed_pixels']==v for k,v in deltas.items()),'mobile recomputed delta mismatch')
    for name in ('stopped','attack-restored','bullet-restored','explosive-restored','repaired','reset','scrolled'):
        need(rgb[name]==rgb['healthy'] and deltas[name]==0,'mobile world did not restore or scroll moved world')
    for name,minimum in [('navigate',100),('attack',30),('bullet',20),('explosive',50),('sinking',100),('sunk',10001)]:
        need(deltas[name]>=minimum and rgb[name]!=rgb['healthy'],'missing mobile action pixels')
    need(rgb['bullet']!=rgb['explosive'] and rgb['sinking']!=rgb['sunk'],'mobile effects not distinct')
    return deltas

def verify(archive,manifest):
    report=json.loads(archive['report.json'])
    need(type(report.get('schema')) is int and report['schema']==1 and report.get('passed') is True and report.get('errors')==[],'mobile replay not successful')
    need(commit(report.get('source_commit')) and digest(report.get('bundle_sha256')) and report['source_commit']==manifest['source_commit'] and report['bundle_sha256']==manifest['bundle_sha256'],'mobile package identity mismatch')
    need(report.get('revision',manifest['m03'])==manifest['m03'],'mobile revision differs')
    need(report.get('viewport')==[WIDTH,HEIGHT] and report.get('rect')=={'x':0,'y':48,'width':WORLD,'height':HEIGHT-48},'mobile viewport identity')
    need(all(isinstance(report.get(k),str) and report[k] for k in ('model_id','viewport_id')),'missing model or viewport identity')
    return {'source_commit':report['source_commit'],'bundle_sha256':report['bundle_sha256'],'revision':manifest['m03'],'input':verify_inputs(report),'pixel_deltas':verify_frames(archive,report),'frames':len(FRAMES),'exact_restorations':6}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('touch',type=Path)
    p.add_argument('browser',type=Path)
    p.add_argument('bundle',type=Path)
    args=p.parse_args()
    archive=({p.name:p.read_bytes() for p in args.touch.iterdir() if p.is_file()} if args.touch.is_dir() else read_zip(args.touch))
    manifest=json.loads(read_zip(args.browser)['studio-version.json'])
    verify_bundle(args.bundle,manifest)
    print(json.dumps(verify(archive,manifest),sort_keys=True))

if __name__=='__main__':
    main()
