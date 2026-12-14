"""Conservative eight-emblem raster gate; not a hitbox or full-UI audit."""
import argparse
import hashlib
import io
import json
import zipfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ORIGINAL_SHA='15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
CLIPPED_SHA='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
FRAME='pending_orders/android/launch.png'
ORIGINAL_FRAME='9e55b3ac5606128eadf61c6186a0d6a3403bc57deb845f758b119c4e6e74130a'
CLIPPED_FRAME='6850a8a95b251a75fd0790362629f4f16cf324c8c5b01d139592846e14f3dae8'
CENTERS=(438,680,922,1164,1406,1648,1892,2134)
MIN_SCORE=.90
MARGIN=8


def require(ok,message):
    if not ok: raise ValueError(message)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def archived_frame(path,archive_sha,frame_sha):
    require(sha(Path(path).read_bytes())==archive_sha,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None,'Archive CRC mismatch')
        raw=z.read(FRAME)
    require(sha(raw)==frame_sha,'Frame SHA mismatch')
    return decode(raw)


def decode(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=='PNG' and im.size==(2280,1080),'Frame geometry mismatch')
        return np.asarray(im.convert('RGB'))


def inspect(reference,frame,bar_top):
    require(reference.shape==frame.shape==(1080,2280,3),'Frame geometry mismatch')
    require(type(bar_top) is int and 960<=bar_top<=1080,'Invalid safe area')
    # Each icon is distinct; use complete raster including lower border.
    # Constrain x and y to the known home footer, and permit modest reflow.
    results=[]
    for index,x in enumerate(CENTERS,1):
        template=reference[970:1050,x-40:x+40]
        left,right=max(0,x-110),min(2280,x+110)
        top=bar_top-270
        search=frame[top:bar_top-MARGIN,left:right]
        best=None
        # Include odd pixel sizes: the actual 1014/1080 fit produces 75px.
        # Keep the original score, bottom-quarter and clearance thresholds.
        for size in range(60,97):
            resized=cv2.resize(template,(size,size),interpolation=cv2.INTER_AREA if size<80 else cv2.INTER_LINEAR)
            scores=cv2.matchTemplate(search,resized,cv2.TM_CCOEFF_NORMED)
            _,score,_,(sx,sy)=cv2.minMaxLoc(scores)
            if best is None or score>best[0]:best=(score,sx,sy,size,resized)
        score,sx,sy,size,resized=best
        patch=search[sy:sy+size,sx:sx+size]
        # Independently compare the bottom quarter; a clipped emblem cannot
        # qualify merely from a high similarity in its upper part.
        q=3*size//4
        lower=float(cv2.matchTemplate(patch[q:],resized[q:],cv2.TM_CCOEFF_NORMED)[0,0])
        bbox=[left+sx,top+sy,left+sx+size,top+sy+size]
        passed=score>=MIN_SCORE and lower>=MIN_SCORE and bar_top-bbox[3]>=MARGIN
        results.append({'index':index,'bbox':bbox,'score':round(float(score),6),
                        'lower_score':round(lower,6),'clearance_px':bar_top-bbox[3],'pass':bool(passed)})
    # Same row, non-overlapping, and all eight distinct expected positions.
    centers=[(r['bbox'][1]+r['bbox'][3])/2 for r in results]
    aligned=max(centers)-min(centers)<=12
    disjoint=all(a['bbox'][2]<b['bbox'][0] for a,b in zip(results,results[1:]))
    passed=all(r['pass'] for r in results) and aligned and disjoint
    return {'scope':'eight_faction_emblems_only','bar_top':bar_top,'icons':results,
            'row_aligned':aligned,'disjoint':disjoint,'faction_row_pass':passed,
            'hitbox_certified':False,'full_ui_certified':False,'production_approved':False}


def fixtures(original,clipped):
    ref=archived_frame(original,ORIGINAL_SHA,ORIGINAL_FRAME)
    bad=archived_frame(clipped,CLIPPED_SHA,CLIPPED_FRAME)
    a=inspect(ref,ref,1080)
    b=inspect(ref,bad,1014)
    require(a['faction_row_pass'],'Original full row rejected')
    require(not b['faction_row_pass'],'Actual clipped row accepted')
    # Synthetic visual fixtures only: simulate a footer moving upward or
    # a uniformly scaled viewport, never label these as game renders.
    shifted=ref.copy(); shifted[850:]=0; shifted[894:1014]=ref[960:1080]; shifted[1014:]=0
    c=inspect(ref,shifted,1014)
    require(c['faction_row_pass'],'Shifted intact row rejected')
    scaled=np.zeros_like(ref)
    scaled[:1014]=cv2.resize(ref,(2280,1014),interpolation=cv2.INTER_AREA)
    # Nonuniform resizing is intentionally not assumed to be a valid match;
    # test a uniform scaled copy with the original centers translated.
    fitted=np.zeros_like(ref)
    width=round(2280*1014/1080); start=(2280-width)//2
    fitted[:1014,start:start+width]=cv2.resize(ref,(width,1014),interpolation=cv2.INTER_AREA)
    d=inspect(ref,fitted,1014)
    require(d['faction_row_pass'],'Uniformly fitted intact row rejected')
    missing=shifted.copy(); missing[894:1014,1360:1455]=0
    e=inspect(ref,missing,1014)
    require(not e['faction_row_pass'],'Missing emblem accepted')
    substituted=shifted.copy(); substituted[894:1014,1366:1446]=shifted[894:1014,398:478]
    f=inspect(ref,substituted,1014)
    require(not f['faction_row_pass'],'Substituted emblem accepted')
    return {'scope':'historical_and_synthetic_visual_fixtures','tests':6,'original':a,'clipped':b,
            'synthetic_shifted':c,'synthetic_uniform_fit':d,'synthetic_missing':e,'synthetic_substitution':f,
            'candidate_checked':False,'full_ui_certified':False,'production_approved':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('original',type=Path)
    p.add_argument('--clipped',type=Path)
    p.add_argument('--frame',type=Path)
    p.add_argument('--bar-top',type=int)
    a=p.parse_args()
    if a.clipped and not a.frame:result=fixtures(a.original,a.clipped)
    elif a.frame and a.bar_top is not None and not a.clipped:
        ref=archived_frame(a.original,ORIGINAL_SHA,ORIGINAL_FRAME)
        raw=a.frame.read_bytes();result=inspect(ref,decode(raw),a.bar_top)
        result['frame_sha256']=sha(raw)
    else:p.error('Use --clipped or --frame with --bar-top')
    print(json.dumps(result,indent=2))
    if a.frame and not result['faction_row_pass']:raise SystemExit(1)
