"""Negative tests using genuine M08 Android and native motion artifacts."""
import argparse
import io
import json
from pathlib import Path
from zipfile import ZipFile, ZIP_STORED
import review_m08_android_crossproof as r


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('apk','identity','motion'):
        p.add_argument(name,type=Path)
        p.add_argument(name+'_sha256')
    p.add_argument('commit')
    args=p.parse_args()
    a=r.read_archive(args.apk,args.apk_sha256)['TARVOKA-debug.apk']
    i=json.loads(r.read_archive(args.identity,args.identity_sha256)['TARVOKA-debug.identity.json'])
    m=r.read_archive(args.motion,args.motion_sha256)
    c=args.commit
    r.review(a,i,m,c)
    done=[]
    def reject(name,apk=a,identity=i,motion=m,commit=c):
        try:
            r.review(apk,identity,motion,commit)
        except (ValueError,KeyError) as e:
            done.append((name,str(e)))
        else:
            raise AssertionError(name)
    reject('wrong APK checkout',identity={**i,'source_commit':'0'*40})
    reject('wrong motion checkout',motion={**m,'m08-confirmed-motion/checkout.txt':b'0'*40})
    reject('physical claim',identity={**i,'physical_android_validation':True})
    reject('wrong ABI',identity={**i,'abis':['x86_64']})
    reject('wrong APK hash',identity={**i,'apk_sha256':'0'*64})
    reject('missing source',motion={**m,'m08-confirmed-motion/source-sha256.txt':m['m08-confirmed-motion/source-sha256.txt'].split(b'\n',1)[1]})
    reject('native fail marker',motion={**m,'m08-confirmed-motion/live.log':m['m08-confirmed-motion/live.log']+b'\nFAIL M08'})
    files=r.archive(a)
    for name,patch in [
        ('missing compiled module',{'assets/scripts/ui/M08BattleMotionV1.gdc':None}),
        ('wrong remap',{'assets/scripts/ui/M08BattleReceiptsV1.gd.remap':b'bad'}),
        ('bad ELF',{'lib/arm64-v8a/libgodot_android.so':b'not ELF'}),
        ('test leakage',{'assets/tests/bad.gdc':b'GDSC'})
    ]:
        d={**files,**patch}
        s=io.BytesIO()
        with ZipFile(s,'w',ZIP_STORED) as z:
            for n,b in d.items():
                if b is not None:
                    z.writestr(n,b)
        apk=s.getvalue()
        reject(name,apk=apk,identity={**i,'apk_bytes':len(apk),'apk_sha256':r.sha(apk)})
    assert len(done)==11
    print(json.dumps(done,indent=2))
    print('PASS M08 Android crossproof negative fixtures:',len(done))


if __name__=='__main__':
    main()
