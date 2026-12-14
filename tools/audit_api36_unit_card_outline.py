"""Additional visual gate for the selected-unit HUD, independent of End Turn."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageDraw

OLD_SHA='15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
BAD_SHA='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
P='pending_orders/android/'
SIZE=(2280,1080)
MARGIN=8


def need(ok,msg):
    if not ok: raise ValueError(msg)


def sha(data):return hashlib.sha256(data).hexdigest()


def gold(p):
    r,g,b=p
    return r>=220 and 140<=g<=235 and b<=150 and r-g>=10 and g-b>=60


def decode(data):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format=='PNG' and im.size==SIZE,'Unexpected screenshot geometry')
        return im.convert('RGB')


def outline(image):
    """Require the whole left card: paired long gold edges and two continuous sides.

    Restrict to lower-left HUD region; refuse ambiguous layouts rather than infer a hitbox.
    """
    need(image.size==SIZE,'Unexpected screenshot geometry')
    left,top,right,bottom=0,760,700,1080
    crop=image.convert('RGB').crop((left,top,right,bottom));w,h=crop.size
    mask=[gold(p) for p in crop.getdata()]
    runs=[]
    for j in range(h):
        start=None
        for i in range(w+1):
            yes=i<w and mask[j*w+i]
            if yes and start is None:start=i
            elif not yes and start is not None:
                if 280<=i-start<=620:runs.append((j+top,start+left,i+left))
                start=None
    groups=[]
    for y,l,r in runs:
        if groups and y==groups[-1][-1][0]+1 and abs(l-groups[-1][-1][1])<=16 and abs(r-groups[-1][-1][2])<=16:
            groups[-1].append((y,l,r))
        else:groups.append([(y,l,r)])
    # A uniformly rescaled outline can have one saturated scanline with
    # anti-aliased gold on BOTH adjacent rows. Keep the strict primary mask;
    # require independent continuous support across the interior span.
    pixels=list(crop.getdata())
    def supported(group):
        if len(group)>=2:return True
        y,l,r=group[0]
        if not top<y<bottom-1:return False
        start,finish=l+12,r-12
        def warm(p):
            rr,gg,bb=p
            return rr>=180 and 140<=gg<=235 and bb<=150 and rr-gg>=10 and gg-bb>=60
        return all(sum(warm(pixels[(yy-top)*w+x-left]) for x in range(start,finish))/(finish-start)>=.95
                   for yy in (y-1,y+1))
    groups=[g for g in groups if supported(g)]
    candidates=[]
    for u in groups:
        for d in groups:
            a,b=u[0][0],d[-1][0]+1
            if not 70<=b-a<=180:continue
            ul,ur=min(t[1] for t in u),max(t[2] for t in u)
            dl,dr=min(t[1] for t in d),max(t[2] for t in d)
            if abs(ul-dl)>12 or abs(ur-dr)>12:continue
            l,r=min(ul,dl),max(ur,dr)
            ys=range(a+14,b-14)
            coverage=[sum(any(mask[(y-top)*w+xx-left] for xx in range(max(left,x-16),min(right,x+17))) for y in ys)/len(ys) for x in (l,r-1)]
            if min(coverage)>=.70:candidates.append((l,a,r,b,coverage))
    need(len(candidates)==1,'Missing or ambiguous complete unit-card outline')
    l,a,r,b,sides=candidates[0]
    xs=[x for x in range(max(left,l-16),min(right,r+16)) if sum(mask[(y-top)*w+x-left] for y in range(a,b))>=max(10,(b-a)//4)]
    need(xs,'Missing unit-card vertical extent')
    return dict(visible_outline_bbox=[min(xs),a,max(xs)+1,b],side_coverage=sides)


def inspect(image,bar_top):
    need(type(bar_top) is int and 960<=bar_top<1080,'Unexpected navigation bar geometry')
    result=outline(image);margin=bar_top-result['visible_outline_bbox'][3]
    need(margin>=MARGIN,'Unit-card outline overlaps or lacks navigation-bar clearance')
    return dict(result,outline_clearance_px=margin,navigation_bar_top=bar_top,scope='selected_unit_card_visual_outline_only',hitbox_certified=False,full_ui_certified=False,game_certified=False,hardware_certified=False)


def candidate(root):
    root=Path(root);r=json.loads((root/'pending-order-receipt.json').read_text())
    need(r.get('schema')==7 and r.get('status')=='PASS' and r.get('edge_callback_count')==1,'Original game contract not passed')
    dev=json.loads((root/'device.json').read_text());need(dev.get('sdk')=='36' and dev.get('navigation_mode')=='2','Unexpected device scope')
    action=json.loads((root/'cancel_a-tap.json').read_text());raw=(root/'cancel_a-before.png').read_bytes()
    need(action.get('name')=='cancel_a' and action.get('pid')==r['original_pid'] and action['captures']['before']==sha(raw),'Frame provenance mismatch')
    tops=[]
    for phase in ('before','dispatch','after'):
        p=root/f'focus-tap-cancel_a-{phase}.json';data=p.read_bytes();f=json.loads(data)
        need(r['focus'][p.name]==sha(data) and f['pid']==action['pid'],'Focus provenance mismatch')
        rows=set(re.findall(r'type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)',f['windows']))
        need(len(rows)==1,'Missing or ambiguous navigation geometry');l,t,rr,b,visible,side=next(iter(rows))
        need((l,rr,b,visible,side)==('0','2280','1080','true','BOTTOM'),'Wrong visible navigation rectangle');tops.append(int(t))
    need(len(set(tops))==1,'Navigation geometry changed')
    return dict(inspect(decode(raw),tops[0]),frame_sha256=sha(raw),apk_sha256=r['apk_sha256'],live_candidate_visual_checked=True)


def fixtures(old,bad):
    def frame(path,digest,count):
        need(sha(Path(path).read_bytes())==digest,'Archive SHA mismatch')
        with zipfile.ZipFile(path) as z:
            need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,'Archive CRC/inventory mismatch')
            raw=z.read(P+'cancel_a-before.png');act=json.loads(z.read(P+'cancel_a-tap.json'))
            need(sha(raw)==act['captures']['before'],'Frame hash mismatch');return decode(raw)
    original=frame(old,OLD_SHA,111);clipped=frame(bad,BAD_SHA,277)
    result=outline(original);need(result['visible_outline_bbox']==[27,914,510,1050],'Original unit-card extent changed')
    # Move only the archived card in a synthetic image to exercise detector;
    # this is a fixture, never a render of a changed game.
    tile=original.crop((15,900,530,1065));shifted=original.copy()
    ImageDraw.Draw(shifted).rectangle((15,900,529,1064),fill=(15,20,24))
    shifted.paste(tile,(15,836));good=inspect(shifted,1014);need(good['outline_clearance_px']==28,'Synthetic margin mismatch')
    tests=2
    def reject(name,im,phrase):
        nonlocal tests
        try:inspect(im,1014)
        except ValueError as e:need(phrase in str(e),name+' wrong rejection: '+str(e));tests+=1
        else:raise ValueError(name+' unexpectedly accepted')
    reject('original overlaps',original,'overlaps')
    reject('real candidate clipped',clipped,'complete unit-card outline')
    duplicate=shifted.copy();duplicate.paste(tile,(15,760));reject('ambiguous outlines',duplicate,'complete unit-card outline')
    partial=shifted.copy();ImageDraw.Draw(partial).rectangle((0,976,699,1079),fill=(0,0,0));reject('synthetic bottom clipped',partial,'complete unit-card outline')
    return dict(scope='exact historical frames and synthetic positive fixture',tests=tests,original=result,synthetic_margin_px=28,real_candidate_visual_pass=False,full_ui_certified=False,hardware_certified=False,production_approved=False)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);m=p.add_mutually_exclusive_group(required=True)
    m.add_argument('--self-test',nargs=2,type=Path);m.add_argument('--candidate',type=Path);a=p.parse_args()
    print(json.dumps(fixtures(*a.self_test) if a.self_test else candidate(a.candidate),indent=2))
