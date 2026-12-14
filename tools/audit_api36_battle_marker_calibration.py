"""Read-only calibration of the four classic-training battle markers.

Uses the authenticated initial battle raster. No input is dispatched, no
hitbox is certified; proposals must be checked against actual game states.
"""
import argparse
import hashlib
import io
import json
import math
import zipfile
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ARCHIVE_SHA='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
FRAME_SHA='e25a85e1e55213e848a494a088742a68463817db1db922bce3325b0b8890853e'
FRAME='pending_orders/android/battle-initial.png'
COLORS=((35,117,243),(229,41,50))
NAMES=('A','B','X','Y')
POINTS={'select_a':[924.5,270.5],'select_b':[600.5,432.0],
        'preview_a':[1032.5,324.5],'preview_b':[708.5,486.0]}


def require(ok,message):
    if not ok:raise ValueError(message)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def decode(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=='PNG' and im.size==(2280,1080),'Screenshot geometry mismatch')
        return np.asarray(im.convert('RGB'))


def reference(path):
    require(sha(Path(path).read_bytes())==ARCHIVE_SHA,'Reference archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None,'Reference archive CRC mismatch')
        raw=z.read(FRAME)
    require(sha(raw)==FRAME_SHA,'Reference frame SHA mismatch')
    return decode(raw)


def markers(frame,bar_top):
    require(frame.shape==(1080,2280,3) and type(bar_top) is int and 900<=bar_top<=1080,'Invalid visible frame geometry')
    result={}
    for color,names in zip(COLORS,(NAMES[:2],NAMES[2:])):
        mask=np.all(np.abs(frame.astype(np.int16)-color)<=8,axis=2).astype(np.uint8)
        _,_,stats,_=cv2.connectedComponentsWithStats(mask)
        rows=[]
        for x,y,w,h,area in stats[1:]:
            x,y,w,h,area=map(int,(x,y,w,h,area))
            if 48<=w<=95 and 48<=h<=95 and .88<=w/h<=1.13 and .55<=area/(w*h)<=1.0:
                rows.append((x,y,w,h,area))
        require(len(rows)==2,'Missing or ambiguous faction markers')
        rows.sort(key=lambda a:a[1])
        require(rows[0][0]>rows[1][0] and rows[1][1]-rows[0][1]>80,'Unexpected marker ordering')
        for name,(x,y,w,h,area) in zip(names,rows):
            require(8<=x and x+w<=2272 and 100<=y and y+h<=bar_top-8,'Marker outside safe visible content')
            patch=frame[y:y+h,x:x+w]
            # White letter in the central region. Exclude the HP text below.
            patch=cv2.resize(patch,(72,72),interpolation=cv2.INTER_LINEAR)
            glyph=np.all(patch[14:58,14:58]>=205,axis=2).astype(np.uint8)
            require(12<=int(glyph.sum())<=250,'Missing or invalid marker letter')
            result[name]={'bbox':[x,y,x+w,y+h],'center':[x+w/2,y+h/2], 'area':area,'glyph':glyph}
    return result


def glyph_score(a,b):
    # Allow a small shift for glyph subpixel placement after reflow, not a
    # different letter. Compare glyph pixels rather than same-color disks.
    scores=[]
    for dx in range(-2,3):
        for dy in range(-2,3):
            shifted=np.roll(b,(dy,dx),axis=(0,1))
            union=np.count_nonzero(a|shifted)
            scores.append(np.count_nonzero(a&shifted)/max(union,1))
    return max(scores)


def calibrate(ref,frame,bar_top):
    old,new=markers(ref,1014),markers(frame,bar_top)
    scores={}
    for name in NAMES:
        own=glyph_score(old[name]['glyph'],new[name]['glyph'])
        others=max(glyph_score(old[k]['glyph'],new[name]['glyph']) for k in NAMES if k!=name)
        require(own>=.65 and own-others>=.08,'Marker identity ambiguous: '+name)
        scores[name]={'own':round(own,6),'other_best':round(others,6)}
    a=np.array([old[k]['center'] for k in NAMES],dtype=float)
    b=np.array([new[k]['center'] for k in NAMES],dtype=float)
    # Fit uniform scale and translation, no rotation/shear. A large residual
    # means marker layout/camera or state changed; never extrapolate in that case.
    ac=a-a.mean(axis=0);bc=b-b.mean(axis=0)
    scale=float((ac*bc).sum()/(ac*ac).sum())
    offset=b.mean(axis=0)-scale*a.mean(axis=0)
    residual=np.linalg.norm(a*scale+offset-b,axis=1)
    require(.72<=scale<=1.16 and float(residual.max())<=3.0,'Inconsistent battle geometry')
    for name in NAMES:
        oldbox,newbox=old[name]['bbox'],new[name]['bbox']
        for axis in (0,1):
            ratio=(newbox[axis+2]-newbox[axis])/(oldbox[axis+2]-oldbox[axis])
            require(abs(ratio-scale)<=.06,'Marker size inconsistent with map scale')
    proposed={}
    for name,p in POINTS.items():
        x,y=map(float,np.array(p)*scale+offset)
        require(8<=x<=2272 and 8<=y<=bar_top-8,'Proposed point outside safe content')
        proposed[name]=[round(x,2),round(y,2)]
    return {'scope':'initial_classic_training_raster_calibration_only','scale':round(scale,8),
            'offset':[round(float(v),5) for v in offset], 'max_residual_px':round(float(residual.max()),6),
            'markers':{k:{'bbox':new[k]['bbox'],'center':new[k]['center'],'glyph_match':scores[k]} for k in NAMES},
            'proposed_visual_points':proposed,'input_authorized':False,'hitbox_certified':False,
            'battle_state_certified':False,'runtime_certified':False,'production_approved':False}


def fixtures(ref):
    original=calibrate(ref,ref,1014)
    require(original['scale']==1 and original['max_residual_px']==0,'Original identity fit mismatch')
    # Synthetic resized and translated raster, not a new game screenshot.
    def transform(s,dx,dy):
        return cv2.warpAffine(ref,np.array([[s,0,dx],[0,s,dy]],dtype=float),(2280,1080),flags=cv2.INTER_LINEAR,borderValue=(15,20,24))
    shifted=transform(.94,42,-17)
    shifted[1014:]=0
    fitted=calibrate(ref,shifted,1014)
    require(abs(fitted['scale']-.94)<.005 and fitted['max_residual_px']<2,'Synthetic fit mismatch')
    def reject(name,frame,reason):
        try:calibrate(ref,frame,1014)
        except ValueError as exc:require(reason in str(exc),name+': '+str(exc));return str(exc)
        raise ValueError(name+' accepted')
    boxes=markers(ref,1014)
    x,y,r,b=boxes['A']['bbox']
    missing=ref.copy();missing[y:b,x:r]=0
    moved=missing.copy();moved[y+20:b+20,x+30:r+30]=ref[y:b,x:r]
    swapped=ref.copy();x2,y2,r2,b2=boxes['B']['bbox'];swapped[y:b,x:r]=cv2.resize(ref[y2:b2,x2:r2],(r-x,b-y))
    # Insert a third marker of the same faction in an empty region.
    extra=ref.copy();extra[400:400+b-y,1800:1800+r-x]=ref[y:b,x:r]
    negatives={
        'missing':reject('missing',missing,'Missing or ambiguous'),
        'moved':reject('moved',moved,'Inconsistent battle geometry'),
        'substituted_letter':reject('letter',swapped,'Marker identity ambiguous'),
        'extra_marker':reject('extra',extra,'Missing or ambiguous')}
    return {'scope':'historical_and_synthetic_raster_fixtures','tests':6,'original':original,'synthetic_fit':fitted,
            'negative_rejections':negatives,'runtime_certified':False,'production_approved':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('reference',type=Path);p.add_argument('--frame',type=Path);p.add_argument('--bar-top',type=int,default=1014)
    args=p.parse_args();ref=reference(args.reference)
    if args.frame:
        raw=args.frame.read_bytes();r=calibrate(ref,decode(raw),args.bar_top);r['frame_sha256']=sha(raw)
    else:r=fixtures(ref)
    print(json.dumps(r,indent=2))
