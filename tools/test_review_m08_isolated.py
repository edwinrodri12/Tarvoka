"""Replay negative evidence fixtures against the actual isolated preview archives."""
import argparse
import copy
import json
from pathlib import Path
from review_m08_isolated import archive, review

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('web','evidence'):
        p.add_argument(name,type=Path)
        p.add_argument(name+'_sha256')
    p.add_argument('source_commit')
    a=p.parse_args()
    w=archive(a.web,a.web_sha256)
    e=archive(a.evidence,a.evidence_sha256)
    c=a.source_commit
    review(w,e,c)
    results=[]
    def reject(name,fn):
        try:
            fn()
        except (ValueError,KeyError,IndexError,AssertionError) as exc:
            results.append((name,str(exc)))
        else:
            raise AssertionError('accepted '+name)
    def mutate_report(name,fn):
        d=copy.deepcopy(json.loads(e['m08-browser/report.json']))
        fn(d)
        ee=dict(e)
        ee['m08-browser/report.json']=json.dumps(d).encode()
        reject(name,lambda:review(w,ee,c))
    reject('wrong commit',lambda:review(w,e,'0'*40))
    reject('corrupt pack',lambda:review({**w,'index.pck':w['index.pck'][:-1]+bytes([w['index.pck'][-1]^1])},e,c))
    reject('archive wrong sha',lambda:archive(a.web,'0'*64))
    reject('missing native frame',lambda:review(w,{k:v for k,v in e.items() if k!='m08-shared/m08-844-D3.png'},c))
    mutate_report('duplicate case',lambda d:d.__setitem__(1,d[0]))
    mutate_report('wrong revision',lambda d:d[0]['direct'].__setitem__('revision','1.3'))
    mutate_report('clipped viewport',lambda d:d[0]['direct']['envelope'].__setitem__('left',-.1))
    mutate_report('small control',lambda d:d[0]['direct'].__setitem__('min_touch_height',30))
    mutate_report('same model ID',lambda d:d[0]['manual'].__setitem__('returned',d[0]['manual']['initial']))
    mutate_report('console error',lambda d:d[0].__setitem__('errors',['SCRIPT ERROR']))
    mutate_report('bad RGB digest',lambda d:d[0].__setitem__('rgb_sha256','0'*64))
    mutate_report('missing D3 fire',lambda d:d[1]['direct'].__setitem__('visible_fire',False))
    mutate_report('wrong viewport',lambda d:d[0]['direct'].__setitem__('same_viewport',False))
    print(json.dumps(results,indent=2))
    print('PASS M08 offline negative fixtures:',len(results))

if __name__=='__main__':
    main()
