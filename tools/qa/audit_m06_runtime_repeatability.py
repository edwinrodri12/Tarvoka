#!/usr/bin/env python3
"""Compare independent repeats of each exact diagnostic APK, not different APKs."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import zipfile
from PIL import Image, ImageChops

CASES = (
    ('f65cd3050bfaab94d910c4223496c8a23c842e2af865d3e9a342e4acda9aca39', False),
    ('5beffbdf6c7112364a2317024ade639f2bd9a1ae275c30b0168acc1c24d1232b', False),
    ('3cf28bb3e21051f8f4e0ec957dd052dec2666882dc1bf4f512a940184c1f6765', True),
    ('70e584bf163aaf038949674957a6b6538f721f14d11dc03d2e65abb5dbb67d9c', True),
)
PINS = {
    False: ('12089d35dac479dfd7ccda359397281dc0862682', '276513c049cc69fc052e287a032145b5cfaacff4', '7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643'),
    True: ('8018697ab61ee8b5cc7d11a36e2c2024245f623a', '444ce076acd88b087918b6bdac55a3108fcba1e6', '3b4449c171d69aecaa971478e3547a10ae575b13b1dd2e6c14bc870ac0120ca5'),
}
REFERENCE = 'bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2'


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def collect(read, menu):
    source, harness, apk = PINS[menu]
    require(read('source_commit.txt').decode().strip()==source and read('harness_commit.txt').decode().strip()==harness, 'Source/harness identity')
    require(sha(read('pending-reference.json'))==REFERENCE, 'Reference identity')
    r = json.loads(read('android/pending-order-receipt.json'))
    a = json.loads(read('archive-replay.json'))
    require(r['status']==a['status']=='PASS' and r['apk_sha256']==a['apk_sha256']==apk and r['reference_sha256']==a['reference_sha256']==REFERENCE, 'APK proof identity')
    require(r['taps']==a['taps']==13 and r['back_events']==r['edge_callback_count']==1 and r['manual_slot_absent'] is True, 'Tactical actions')
    require(len(r['states'])==3 and len(r['checkpoints'])==15 and not set(r['states']) & set(r['checkpoints']), 'Save inventory')
    saved = {}
    for name, digest in (r['states'] | r['checkpoints']).items():
        raw = read('android/'+name+'.json')
        require(sha(raw)==digest, 'Save hash mismatch: '+name)
        saved[name]=raw
    h = json.loads(read('safe-hud-phase-replay.json'))
    require(h['status']=='PASS' and h['phases']==len(h['records'])==18 and h['production_approved'] is False, 'Tactical geometry receipt')
    geometry = {k:{f:v for f,v in row.items() if f not in ('pid','log_sha256','focus_sha256')} for k,row in h['records'].items()}
    require(sum(len(row['controls']) for row in geometry.values())==133, 'Control count')
    require(len(a['frames'])==12, 'Tactical frame inventory')
    frames = {}
    for name,row in a['frames'].items():
        path='android/'+name+'.png'
        raw=read(path)
        require(sha(raw)==row['sha256'], 'Frame hash mismatch: '+path)
        frames[path]=raw
    actions=[]
    if menu:
        m=json.loads(read('safe-menu-replay.json'))
        require(m['status']=='PASS' and m['route_taps']==14 and m['home_entries']==2 and m['verified_focus_phases']==42 and m['scroll_actions']==0 and m['unchanged_slots'] is True and m['production_approved'] is False, 'Menu receipt')
        require(read('android/safe-menu/slots-before.json')==read('android/safe-menu/slots-after.json'), 'Menu changed slots')
        for i in range(14):
            path=f'android/safe-menu/{i:02}/'
            actions.append(json.loads(read(path+'action.json')))
            for name in ('before.png','after.png'):
                frames[path+name]=read(path+name)
    for name,raw in frames.items():
        with Image.open(io.BytesIO(raw)) as im:
            require(im.format=='PNG' and im.size==(2280,1080), 'Frame format: '+name)
            im.load()
    return {'apk':apk,'saved':saved,'geometry':geometry,'frames':frames,'actions':actions,'pids':(r['original_pid'],r['cold_pid'])}


def load(path, case):
    digest,menu=case
    raw=Path(path).read_bytes()
    require(sha(raw)==digest, 'Archive SHA256')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        require(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None, 'Archive inventory/CRC')
        return collect(z.read,menu)


def pair(a,b,menu):
    require(a['apk']==b['apk'] and a['pids']!=b['pids'], 'Not independent repeats of the same APK')
    require(a['saved']==b['saved'] and a['geometry']==b['geometry'], 'Save or tactical geometry differs')
    require(a['actions']==b['actions'] and set(a['frames'])==set(b['frames']), 'Action or frame roster differs')
    changed=[]
    for name,raw in sorted(a['frames'].items()):
        other=b['frames'][name]
        if raw!=other:
            with Image.open(io.BytesIO(raw)) as im, Image.open(io.BytesIO(other)) as im2:
                bounds=ImageChops.difference(im.convert('RGB'),im2.convert('RGB')).getbbox()
            changed.append({'path':name,'rgb_difference_bounds':bounds})
    require(not menu or not changed, 'Menu diagnostic repeat has different accepted frames')
    return {'apk':a['apk'],'save_files_identical':len(a['saved']),'geometry_phases_identical':len(a['geometry']), 'actions_identical':len(a['actions']),'png_pairs_identical':len(a['frames'])-len(changed),'png_pairs_total':len(a['frames']),'changed_frames':changed,'pids':[a['pids'],b['pids']]}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archives',nargs=4)
    args=p.parse_args()
    rows=[load(path,case) for path,case in zip(args.archives,CASES)]
    require(all(row['saved']==rows[0]['saved'] for row in rows), 'Cross-variant saved state differs')
    print(json.dumps({'status':'PASS','tactical':pair(rows[0],rows[1],False),'menus':pair(rows[2],rows[3],True),'new_runtime_executed':False,'production_approved':False},indent=2))
    return 0


if __name__=='__main__':
    raise SystemExit(main())
