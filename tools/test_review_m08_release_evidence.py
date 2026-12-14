"""Negative replay fixtures against genuine V1.5 CI artifacts."""
import argparse
import json
from pathlib import Path
import review_m08_release_evidence as r


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ('combined','motion'):
        p.add_argument(n,type=Path);p.add_argument(n+'_sha256')
    p.add_argument('commit');p.add_argument('art_sha256')
    a=p.parse_args()
    c=r.load_zip(a.combined,a.combined_sha256);m=r.load_zip(a.motion,a.motion_sha256)
    r.review(c,m,a.commit,a.art_sha256)
    cases=[]
    def reject(label,cc=c,mm=m,art=a.art_sha256):
        try:
            r.review(cc,mm,a.commit,art)
        except (ValueError,KeyError) as e:
            cases.append((label,str(e)))
        else:
            raise AssertionError(label)
    reject('wrong checkout',mm={**m,r.MOTION+'checkout.txt':b'0'*40})
    reject('wrong approved art',art='0'*64)
    key=r.MOTION+'source-sha256.txt'
    reject('changed shared source',mm={**m,key:m[key].replace(a.art_sha256.encode(),b'0'*64)})
    key=r.COMBINED+'live_map_v1.log'
    reject('failure in native log',cc={**c,key:c[key]+b'\nFAIL M08'})
    key='m08-native/receipt.json';receipt=json.loads(c[key]);receipt['counts']['13']=999
    reject('wrong LOD budget',cc={**c,key:json.dumps(receipt).encode()})
    reject('extra frame',cc={**c,'extra.png':c['m08-native/m08-0.png']})
    reject('missing frame',cc={k:v for k,v in c.items() if k!='m08-native/m08-0.png'})
    reject('substituted inspection capture',cc={**c,'m08-native/m08-0.png':c['m08-native/m08-1.png']})
    reject('substituted motion capture',mm={**m,'m08-live/live-move.png':m['m08-live/live-settled.png']})
    key=r.COMBINED+'rgb-audit.json';audit=json.loads(c[key]);audit.pop('m08-native/m08-0.png')
    reject('missing raster digest',cc={**c,key:json.dumps(audit).encode()})
    assert len(cases)==10
    print(json.dumps(cases,indent=2));print('PASS M08 V1.5 release evidence negatives:',len(cases))

if __name__=='__main__':
    main()
