"""Visual footer gate for exact API36 landscape captures, not all-menu certification."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageDraw

OLD='15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
BAD='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
P='pending_orders/android/'
SIZE=(2280,1080)


def need(ok,msg):
    if not ok: raise ValueError(msg)


def sha(data):return hashlib.sha256(data).hexdigest()


def decode(data):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format=='PNG' and im.size==SIZE,'Wrong landscape frame')
        return im.convert('RGB')


def cyan(p):
    r,g,b=p
    return b>=120 and g>=70 and b-r>=70 and g-r>=40 and b>=g


def outline(image):
    """Two complete long cyan edges and matched continuous left/right sides."""
    need(image.size==SIZE,'Wrong landscape frame')
    y0=760;w=2280;h=320
    mask=[cyan(p) for p in image.convert('RGB').crop((0,y0,w,1080)).getdata()]
    runs=[]
    for y in range(h):
        start=None
        for x in range(w+1):
            yes=x<w and mask[y*w+x]
            if yes and start is None:start=x
            elif not yes and start is not None:
                if x-start>=1700:runs.append((y+y0,start,x))
                start=None
    groups=[]
    for y,l,r in runs:
        if groups and y==groups[-1][-1][0]+1 and abs(l-groups[-1][-1][1])<=16 and abs(r-groups[-1][-1][2])<=16:groups[-1].append((y,l,r))
        else:groups.append([(y,l,r)])
    candidates=[]
    for u in groups:
        for d in groups:
            if min(len(u),len(d))<2:continue
            a,b=u[0][0],d[-1][0]+1
            if not 60<=b-a<=150:continue
            ul,ur=min(t[1] for t in u),max(t[2] for t in u)
            dl,dr=min(t[1] for t in d),max(t[2] for t in d)
            if abs(ul-dl)>18 or abs(ur-dr)>18:continue
            l,r=min(ul,dl),max(ur,dr);ys=range(a+14,b-14)
            sides=[sum(any(mask[(y-y0)*w+xx] for xx in range(max(0,x-18),min(w,x+19))) for y in ys)/len(ys) for x in (l,r-1)]
            if min(sides)>=.80:candidates.append((l,a,r,b,sides))
    need(len(candidates)==1,'Missing or ambiguous complete faction-footer outline')
    l,a,r,b,sides=candidates[0]
    xs=[]
    for x in list(range(max(0,l-18),min(w,l+19)))+list(range(max(0,r-19),min(w,r+19))):
        if sum(mask[(y-y0)*w+x] for y in range(a,b))>=max(10,(b-a)//3):xs.append(x)
    need(xs,'Missing footer side extent')
    return {'visible_outline_bbox':[min(xs),a,max(xs)+1,b],'side_coverage':sides}


def inspect(image,bar_top):
    need(type(bar_top) is int and 960<=bar_top<1080,'Unexpected navigation rectangle')
    r=outline(image);margin=bar_top-r['visible_outline_bbox'][3]
    need(margin>=8,'Footer overlaps or lacks navigation-bar clearance')
    return dict(r,outline_clearance_px=margin,navigation_bar_top=bar_top,scope='faction_footer_outline_only',home_identity_certified=False,all_eight_crest_content_certified=False,full_ui_certified=False,hardware_certified=False,production_approved=False)


def fixtures(old,bad):
    def frame(path,pin,count):
        need(sha(Path(path).read_bytes())==pin,'Archive SHA mismatch')
        with zipfile.ZipFile(path) as z:
            need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,'Archive inventory/CRC mismatch')
            raw=z.read(P+'launch.png');trace=json.loads(z.read(P+'launch-trace.json'))
            return decode(raw),sha(raw)
    original,old_hash=frame(old,OLD,111);clipped,bad_hash=frame(bad,BAD,277)
    r=outline(original);need(r['visible_outline_bbox']==[20,959,2261,1060],'Original footer extent changed')
    tile=original.crop((10,946,2270,1072));shifted=original.copy();ImageDraw.Draw(shifted).rectangle((10,946,2269,1071),fill=(15,20,24));shifted.paste(tile,(10,880))
    good=inspect(shifted,1014);need(good['outline_clearance_px']==20,'Synthetic footer margin mismatch')
    count=2
    def reject(im,phrase):
        nonlocal count
        try:inspect(im,1014)
        except ValueError as e:need(phrase in str(e),'Wrong rejection '+str(e));count+=1
        else:raise ValueError('Unexpected accepted footer')
    reject(original,'overlaps');reject(clipped,'complete faction-footer outline')
    partial=shifted.copy();ImageDraw.Draw(partial).rectangle((0,992,2279,1079),fill=(0,0,0));reject(partial,'complete faction-footer outline')
    # Add a second non-overlapping complete footer in the search region.
    duplicate=shifted.copy();duplicate.paste(tile,(10,760));reject(duplicate,'complete faction-footer outline')
    return dict(scope='historical home captures and synthetic fixture only',tests=count,original=r,old_frame_sha256=old_hash,clipped_frame_sha256=bad_hash,synthetic_clearance_px=20,real_candidate_visual_pass=False,full_ui_certified=False,production_approved=False)


def candidate(root):
    root=Path(root);r=json.loads((root/'geometry-receipt.json').read_text())
    need(r['schema']==1 and r['scope']=='native_root_geometry_smoke_only' and r['game_taps']==0 and r['gesture_sent'] is False and r['initial']['pid']==r['resume']['pid'],'Wrong native probe receipt')
    result={}
    for n in ('initial','resume'):
        row=r[n];raw=(root/(n+'.png')).read_bytes();need(sha(raw)==row['png_sha256'],'Probe PNG hash mismatch')
        tops=[]
        for suffix in ('-focus.json','-focus-after.json'):
            focus=json.loads((root/(n+suffix)).read_text());need(focus['pid']==row['pid'],'Probe PID mismatch')
            rows=set(re.findall(r'type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)',focus['windows']))
            need(len(rows)==1,'Ambiguous probe navigation geometry');l,t,rr,b,v,side=next(iter(rows));need((l,rr,b,v,side)==('0','2280','1080','true','BOTTOM'),'Navigation bar not visible');tops.append(int(t))
        need(len(set(tops))==1 and row['bars']['navigationBars']['rect']==[0,tops[0],2280,1080],'Probe bar mismatch')
        result[n]=dict(inspect(decode(raw),tops[0]),frame_sha256=sha(raw))
    return dict(scope='initial/resumed home footer outline only',apk_sha256=r['apk_sha256'],pid=r['initial']['pid'],frames=result,game_certified=False,hardware_certified=False,production_approved=False)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);m=p.add_mutually_exclusive_group(required=True)
    m.add_argument('--self-test',nargs=2,type=Path);m.add_argument('--candidate',type=Path);a=p.parse_args()
    print(json.dumps(fixtures(*a.self_test) if a.self_test else candidate(a.candidate),indent=2))
