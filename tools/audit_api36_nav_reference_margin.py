"""Historical lab inset vs original game action geometry; never certify live UI."""
import hashlib
import io
import json
import math
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image

MATRIX_SHA = 'da07ee2fa199611ec5ce58267fd639a38856110886abe2290d6e71965cc2cbbd'
GAME_SHA = 'bb9a37733197ce8b7a228c13d66d9bfc7aac3227fa76beab80dbe2ea2a02f0bf'
MATRIX_HEAD = 'd7b317f208eeee55cf6c70c04f19a99364de271c'
GAME_HEAD = 'de497a6266027be60e29aaee766c40cb16189fda'
REF_SHA = 'a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6'
APK_SHA = 'd8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de'
EDGE_SHA = '15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
FRAME_SHA = '33785c1e99f1b4f6a5a0065154b3f17c5d979eb20934558ce9240ce4993a4484'
POINTS = ('home','end_initial','select_a','preview_a','cancel_a','restage_a','confirm_a',
          'select_b','preview_b','home_cold','unselected_b_dest','select_b_cold','restage_b','confirm_b')
MODES = {'normal':(True,True), 'status-hidden':(False,True),
         'navigation-hidden':(True,False), 'immersive':(False,False)}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def checked_zip(path, expected, count):
    require(sha(Path(path).read_bytes()) == expected, 'Archive SHA mismatch')
    z = zipfile.ZipFile(path)
    require(len(z.namelist()) == len(set(z.namelist())) == count and z.testzip() is None,
            'Archive inventory or CRC mismatch')
    return z


def bar(dump, kind, expected):
    rows = set(re.findall(r'type='+kind+r'\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)', dump))
    require(len(rows) == 1, 'Missing or ambiguous system bar')
    l,t,r,b,visible,side = next(iter(rows))
    rect = list(map(int,(l,t,r,b)))
    require(visible == str(expected).lower(), 'Unexpected bar visibility')
    require((rect,side) == (([0,0,2280,66],'TOP') if kind=='statusBars' else ([0,1014,2280,1080],'BOTTOM')),
            'Historical bar geometry changed')
    return rect


def visual_reference(path):
    """Measure visible gold outline on an original immersive game frame only."""
    with checked_zip(path,EDGE_SHA,111) as z:
        root='pending_orders/android/'
        raw=z.read(root+'end_initial-before.png')
        action=json.loads(z.read(root+'end_initial-tap.json'))
        require(sha(raw)==FRAME_SHA and action['captures']['before']==FRAME_SHA and
                action['name']=='end_initial' and action['physical']==[2106,1004], 'Original screenshot/action mismatch')
        focus=json.loads(z.read(root+'focus-tap-end_initial-before.json'))
        require(focus['pid']==action['pid']=='4135', 'Original process mismatch')
        bar(focus['windows'],'statusBars',False)
        bar(focus['windows'],'navigationBars',False)
        with Image.open(io.BytesIO(raw)) as image:
            require(image.format=='PNG' and image.size==(2280,1080),'Original frame geometry mismatch')
            crop=image.convert('RGB').crop((1780,800,2280,1080))
            pixels=[]
            for i,(r,g,b) in enumerate(crop.getdata()):
                if r>=220 and 140<=g<=235 and b<=150 and r-g>=10 and g-b>=60:
                    pixels.append((1780+i%500,800+i//500))
        require(bool(pixels),'Missing original gold outline pixels')
        bbox=[min(x for x,y in pixels),min(y for x,y in pixels),max(x for x,y in pixels)+1,max(y for x,y in pixels)+1]
        overlap=sum(y>=1014 for x,y in pixels)
        require(bbox==[1961,957,2251,1050] and len(pixels)==2012 and overlap==964,'Original outline geometry changed')
        return {'archive_sha256':EDGE_SHA,'frame_sha256':FRAME_SHA,'crop':[1780,800,2280,1080],
                'gold_threshold':'R>=220,140<=G<=235,B<=150,R-G>=10,G-B>=60',
                'visible_gold_bbox':bbox,'gold_pixel_count':len(pixels),'gold_pixels_in_hypothetical_bar':overlap,
                'hypothetical_vertical_overlap_px':bbox[3]-1014,'original_bar_hidden':True,
                'live_candidate_obstruction_proven':False,'is_hitbox_measurement':False}


def audit(matrix, game, edge):
    with checked_zip(matrix,MATRIX_SHA,135) as m, checked_zip(game,GAME_SHA,8) as g:
        require(m.read('harness_commit.txt').decode().strip() == MATRIX_HEAD, 'Matrix head mismatch')
        require(g.read('source_commit.txt').decode().strip() == GAME_HEAD, 'Game source mismatch')
        require(sha(g.read('pending-reference.json')) == REF_SHA and sha(g.read('TARVOKA-playable-emulator-qa.apk')) == APK_SHA,
                'Reference or APK hash mismatch')
        report=json.loads(m.read('result.json'))
        require(report['schema']==3 and report['matrix_valid'] is True and report['game_certified'] is False,
                'Unexpected matrix scope')
        ref=json.loads(g.read('pending-reference.json'))
        require(ref['physical']==[2280,1080] and ref['canvas']==[1520,720] and set(ref['points'])==set(POINTS),
                'Reference geometry mismatch')
        observed=[]
        for round_id in (1,2):
            for mode,(status,nav) in MODES.items():
                for phase in ('before','dispatch','after'):
                    name=f'r{round_id}-{mode}-{phase}-displays.txt'
                    raw=m.read(name)
                    dump=raw.decode()
                    bar(dump,'statusBars',status)
                    nav_rect=bar(dump,'navigationBars',nav)
                    if mode=='status-hidden':
                        observed.append({'name':name,'sha256':sha(raw),'navigation_rect':nav_rect})
        require(len(observed)==6,'Candidate mode snapshot count mismatch')
        positions={}
        for name in POINTS:
            p=ref['points'][name]
            require(len(p)==2 and all(type(x) in (int,float) and math.isfinite(x) and 0<x<1 for x in p),
                    'Invalid original action point')
            points=[[2240,540],[1940,540]] if name=='cancel_a' else [[round(2280*p[0]),round(1080*p[1])]]
            margin=min(min(x,2280-x,y,1014-y) for x,y in points)
            require(margin>=8,'Reference point falls inside system bar margin: '+name)
            positions[name]={'points':points,'margin_px':margin}
        nearest=min(positions,key=lambda n:positions[n]['margin_px'])
        require(nearest=='end_initial' and positions[nearest]['margin_px']==10,'Expected minimum margin changed')
        return {'schema':1,'scope':'historical_lab_inset_vs_original_reference_only',
                'matrix_sha256':MATRIX_SHA,'original_game_sha256':GAME_SHA,'reference_sha256':REF_SHA,
                'apk_sha256':APK_SHA,'bar_snapshots_verified':24,'candidate_mode_snapshots':observed,
                'reference_actions':positions,'reference_action_count':len(positions),
                'minimum_margin_px':10,'minimum_margin_action':nearest,'required_margin_px':8,
                'original_button_visual':visual_reference(edge),
                'candidate_live_layout_verified':False,'full_ui_safe_area_certified':False,
                'game_certified':False,'hardware_certified':False}


if __name__=='__main__':
    if len(sys.argv)!=4:
        raise SystemExit('Usage: audit_api36_nav_reference_margin.py MATRIX.zip GAME.zip RIGHT_EDGE.zip')
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
