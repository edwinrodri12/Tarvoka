#!/usr/bin/env python3
"""Verify converged 3D Back/safe-layout native evidence; never certify Android."""
import argparse
import io
import json
import math
from pathlib import Path, PurePosixPath
from PIL import Image
from verify_combined_qa_archive import Archive, need, sha, image_bytes, unique_json
import verify_converged_native_archive as baseline
import qa_evidence_types as evidence

SOURCE='75ef30f14d1b49ad19ebaab19e56e376388fc97c'
TREE='3f1d77f8e9c9b0fb4d88d88a881a19eac6c6b960'
COUNT=2149
BACK='PASS native Back legal order: single cancel, selection preserved, all save bytes unchanged'
LAYOUT={'schema':1,'battle_view':'3d','physical':[2280,1080],'safe_physical':[0,0,2280,1014],
        'minimum_dispatch_margin_px':8,'desktop_only':True}
CAPTURES=set('active_home active_battle_initial active_battle_first active_command active_resumed active_cold_home active_cold_battle active_battle_third pending_baseline pending_selected_a pending_prepared_a pending_cancelled_a pending_native_back_a pending_committed_a pending_cold_battle pending_committed_b'.split())
PAIRS=(('active_home','active_battle_initial'),('active_battle_first','active_command'),
       ('active_command','active_resumed'),('pending_prepared_a','pending_cancelled_a'),
       ('pending_prepared_a','pending_native_back_a'),('pending_committed_a','pending_committed_b'))


def safe_reference(raw, kind, *, expected_sha256=None):
    """Pinned desktop reference, not a substitute for real physical input proof."""
    need(kind in ('active','pending'),'Unknown reference kind')
    states=('initial','after_first','after_second','after_third') if kind=='active' else ('baseline','after_a','after_b')
    controls=baseline.ACTIVE if kind=='active' else baseline.PENDING
    digest=baseline.reference(raw,controls,states)
    if expected_sha256 is not None:
        need(digest==expected_sha256,'Wrong pinned reference digest')
    r=evidence.parse(raw)
    for tag,p in r['points'].items():
        # Reject also points which would round into the prohibited margin.
        x,y=2280*p[0],1080*p[1]
        need(8<=x<2272 and 8<=y<1006 and 8<=round(x)<2272 and 8<=round(y)<1006,'Unsafe dispatch point: '+tag)
    if kind=='pending':
        before,a,b=(r[k] for k in states)
        def units(s):
            us=s['units']
            need(len(us)==4 and all(isinstance(u,dict) and isinstance(u.get('id'),str) for u in us),'Wrong pending roster')
            by_id={u['id']:u for u in us}
            need(set(by_id)=={'A','B','X','Y'},'Wrong pending unit IDs')
            return by_id
        u0,u1,u2=map(units,(before,a,b))
        others=[{k:v for k,v in state.items() if k!='units'} for state in (before,a,b)]
        need(all(evidence.same(others[0],state) for state in others[1:]),'Non-unit state changed during pending trial')
        for old,new,unit,src,dst in ((u0,u1,'A',[1,2],[2,2]),(u1,u2,'B',[1,5],[2,5])):
            need(evidence.same(old[unit].get('pos'),src) and evidence.same(new[unit].get('pos'),dst) and old[unit].get('moved',False) is False and new[unit].get('moved') is True,'Incorrect legal move '+unit)
            need(all(evidence.same(old[k],new[k]) for k in old if k!=unit),'Unrelated unit changed '+unit)
            need(evidence.same({k:v for k,v in old[unit].items() if k not in ('pos','moved')},{k:v for k,v in new[unit].items() if k not in ('pos','moved')}),'Unrelated unit attribute changed '+unit)
    return digest


def verify(path, *, harness, source=SOURCE, tree=TREE, count=COUNT, extra_patterns=None):
    result=baseline.verify(path,harness=harness,source=source,tree=tree,count=count,extra_patterns=extra_patterns)
    with Archive(path) as a:
        layout=unique_json(a.read('reference-layout.json'))
        need(layout==LAYOUT and type(layout['schema']) is int and layout['desktop_only'] is True,'Wrong desktop safe-layout scope')
        baseline.receipt(a.text('test_android_pending_order_reference.log'),BACK,'native Back')
        refs={kind:safe_reference(a.read('android-'+kind+'-3d.json'),kind,
                                  expected_sha256=result['android_desktop_reference_sha256']['android-'+kind+'-3d.json']) for kind in ('active','pending')}
        names=[PurePosixPath(n).stem for n in a.names if not n.endswith('/') and PurePosixPath(n).suffix=='.png' and ('desktop-3d-calibration' in PurePosixPath(n).parts or PurePosixPath(n).stem in CAPTURES)]
        need(len(names)==16 and set(names)==CAPTURES,'Wrong calibration capture roster')
        digests={}; pixels={}
        for tag in sorted(CAPTURES):
            raw=a.read(tag+'.png')
            digests[tag]=image_bytes(raw,(1520,720))
            with Image.open(io.BytesIO(raw)) as im:
                rgb=im.convert('RGB')
                extrema=rgb.getextrema()
                need(any(low!=high for low,high in extrema),'Uniform calibration capture '+tag)
                pixels[tag]=sha(rgb.tobytes())
        for first,second in PAIRS:
            need(pixels[first]!=pixels[second],'Unchanged calibration surface '+first+' / '+second)
    result.update(status='PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY',native_back_receipt=True,
                  safe_desktop_reference_sha256=refs,desktop_calibration_sha256=digests,
                  desktop_calibration_pixels_sha256=pixels,android_physical_calibration_approved=False)
    return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    p.add_argument('--harness',required=True,help='Exact harness SHA from authenticated CI metadata')
    args=p.parse_args()
    print(json.dumps(verify(args.archive,harness=args.harness),sort_keys=True,indent=2))
