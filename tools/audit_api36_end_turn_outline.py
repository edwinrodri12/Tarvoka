"""Conservative outline check for the existing gold End Turn control, not a hitbox audit."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageDraw

ARCHIVE_SHA = '15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
FRAME_SHA = '33785c1e99f1b4f6a5a0065154b3f17c5d979eb20934558ce9240ce4993a4484'
SIZE = (2280,1080)
MARGIN = 8


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def gold(p):
    r,g,b = p
    return r>=220 and 140<=g<=235 and b<=150 and r-g>=10 and g-b>=60


def outline(image):
    """Find two matching long horizontal borders and continuous vertical sides."""
    require(image.size == SIZE, 'Unexpected screenshot geometry')
    im = image.convert('RGB')
    left, top = 1482,540
    crop = im.crop((left,top,*SIZE))
    w,h = crop.size
    mask = [gold(p) for p in crop.getdata()]
    runs = []
    for j in range(h):
        start = None
        for i in range(w+1):
            yes = i<w and mask[j*w+i]
            if yes and start is None:
                start=i
            elif not yes and start is not None:
                if 150<=i-start<=460:
                    runs.append((j+top,start+left,i+left))
                start=None
    groups=[]
    for y,l,r in runs:
        if groups and y==groups[-1][-1][0]+1 and abs(l-groups[-1][-1][1])<=12 and abs(r-groups[-1][-1][2])<=12:
            groups[-1].append((y,l,r))
        else:
            groups.append([(y,l,r)])
    groups=[g for g in groups if len(g)>=2]
    candidates=[]
    for upper in groups:
        for lower in groups:
            a,b=upper[0][0],lower[-1][0]+1
            if not 50<=b-a<=160:
                continue
            ul=min(t[1] for t in upper); ur=max(t[2] for t in upper)
            ll=min(t[1] for t in lower); lr=max(t[2] for t in lower)
            if abs(ul-ll)>10 or abs(ur-lr)>10:
                continue
            l,r=min(ul,ll),max(ur,lr)
            # The rounded corners lie outside the long horizontal segment.
            # Check each side within a narrow band, excluding the corners.
            ys=range(a+12,b-12)
            side=[]
            for x in (l,r-1):
                count=sum(any(mask[(y-top)*w+(xx-left)] for xx in range(max(left,x-12),min(SIZE[0],x+13))) for y in ys)
                side.append(count/len(ys))
            if min(side)>=0.70:
                candidates.append({'horizontal_bounds':[l,a,r,b], 'side_coverage':side,
                                   'upper_rows':len(upper),'lower_rows':len(lower)})
    require(len(candidates)==1,'Missing or ambiguous complete gold outline')
    result=candidates[0]
    # Refine x bounds using the connected visual border bands only.
    l,a,r,b=result['horizontal_bounds']
    xs=[x for x in range(max(left,l-12),min(SIZE[0],r+12))
        if sum(mask[(y-top)*w+x-left] for y in range(a,b))>=max(10,(b-a)//4)]
    require(xs,'Missing vertical border extent')
    result['visible_outline_bbox']=[min(xs),a,max(xs)+1,b]
    return result


def inspect(image, bar_top, point):
    require(type(bar_top) is int and 960<=bar_top<1080,'Unexpected navigation bar top')
    require(isinstance(point,(list,tuple)) and len(point)==2 and all(type(v) is int for v in point),'Invalid action point')
    out=outline(image)
    l,t,r,b=out['visible_outline_bbox']
    require(bar_top-b>=MARGIN,'Gold outline overlaps or is too close to navigation bar')
    require(l+MARGIN<=point[0]<=r-MARGIN and t+MARGIN<=point[1]<=b-MARGIN,'Action point not within visible outline margin')
    out.update(navigation_bar_top=bar_top, outline_clearance_px=bar_top-b,action_point=list(point),
               scope='visible_gold_outline_only',hitbox_certified=False,full_ui_certified=False,
               game_certified=False,hardware_certified=False)
    return out


def candidate(root):
    root=Path(root)
    receipt=json.loads((root/'pending-order-receipt.json').read_text())
    require(receipt.get('schema')==7 and receipt.get('status')=='PASS' and receipt.get('edge_callback_count')==1,
            'Original pending-order runtime gate not passed')
    device=json.loads((root/'device.json').read_text())
    require(device.get('sdk')=='36' and device.get('navigation_mode')=='2','Unexpected device scope')
    action=json.loads((root/'end_initial-tap.json').read_text())
    raw=(root/'end_initial-before.png').read_bytes()
    require(action.get('name')=='end_initial' and action.get('pid')==receipt['original_pid'] and action['captures']['before']==sha(raw),'Frame/action provenance mismatch')
    tops=[]
    for phase in ('before','dispatch','after'):
        p=root/f'focus-tap-end_initial-{phase}.json'
        data=p.read_bytes()
        require(receipt['focus'][p.name]==sha(data),'Focus digest mismatch')
        focus=json.loads(data)
        require(focus['pid']==action['pid'],'Focus PID mismatch')
        rows=set(re.findall(r'type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)',focus['windows']))
        require(len(rows)==1,'Missing or ambiguous navigation geometry')
        l,t,r,b,visible,side=next(iter(rows))
        require((l,r,b,visible,side)==('0','2280','1080','true','BOTTOM'),'Navigation bar not actually visible')
        tops.append(int(t))
    require(len(set(tops))==1,'Navigation geometry changed')
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=='PNG','Not a PNG frame')
        result=inspect(im,tops[0],action['physical'])
    return dict(result,frame_sha256=sha(raw),apk_sha256=receipt['apk_sha256'],live_candidate_visual_checked=True)


def fixtures(path):
    require(sha(Path(path).read_bytes())==ARCHIVE_SHA,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None,'Archive CRC mismatch')
        raw=z.read('pending_orders/android/end_initial-before.png')
    require(sha(raw)==FRAME_SHA,'Reference frame SHA mismatch')
    image=Image.open(io.BytesIO(raw)).convert('RGB')
    original=outline(image)
    require(original['visible_outline_bbox']==[1961,957,2251,1050],'Original outline extent changed')
    tile=image.crop((1950,946,2262,1061))
    shifted=image.copy()
    draw=ImageDraw.Draw(shifted)
    draw.rectangle((1950,946,2261,1060),fill=(15,20,24))
    shifted.paste(tile,(1950,882))
    result=inspect(shifted,1014,[2106,940])
    require(result['outline_clearance_px']==28,'Synthetic shifted outline clearance mismatch')
    count=2
    def rejected(name, im, point, message):
        nonlocal count
        try:
            inspect(im,1014,point)
        except ValueError as e:
            require(message in str(e),name+': wrong rejection '+str(e))
            count+=1
        else:
            raise ValueError(name+': unexpectedly accepted')
    rejected('unchanged original',image,[2106,1004],'overlaps')
    clipped=image.copy()
    ImageDraw.Draw(clipped).rectangle((0,1014,2279,1079),fill=(0,0,0))
    rejected('bar-obscured border',clipped,[2106,1004],'complete gold outline')
    duplicate=shifted.copy()
    duplicate.paste(tile,(1950,710))
    rejected('ambiguous two controls',duplicate,[2106,940],'complete gold outline')
    rejected('point outside visible outline',shifted,[100,100],'Action point')
    return {'scope':'historical_reference_and_synthetic_visual_fixtures_only','tests':count,
            'original':original,'synthetic_shifted_clearance_px':28,'live_candidate_visual_checked':False,
            'hitbox_certified':False,'full_ui_certified':False,'game_certified':False,'hardware_certified':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    mode=p.add_mutually_exclusive_group(required=True)
    mode.add_argument('--self-test',type=Path)
    mode.add_argument('--candidate',type=Path)
    args=p.parse_args()
    print(json.dumps(fixtures(args.self_test) if args.self_test else candidate(args.candidate),indent=2))
