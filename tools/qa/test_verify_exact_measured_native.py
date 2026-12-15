import copy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile
import verify_exact_measured_native as v


def records():
    run=dict(id=42,run_attempt=2,repository=dict(id=v.REPO_ID,full_name=v.REPO),head_sha=v.HARNESS,head_branch=v.BRANCH,name=v.WORKFLOW,event='push',status='completed',conclusion='success')
    job=dict(id=10,run_id=42,run_attempt=2,head_sha=v.HARNESS,name='native',status='completed',conclusion='success',started_at='2026-12-15T09:00:00Z',completed_at='2026-12-15T09:05:00Z')
    art=dict(id=20,name=v.ARTIFACT,expired=False,size_in_bytes=1,digest='sha256:'+'a'*64,created_at='2026-12-15T09:04:00Z',workflow_run=dict(id=42,repository_id=v.REPO_ID,head_sha=v.HARNESS))
    return run,dict(total_count=1,jobs=[job]),dict(total_count=1,artifacts=[art])


def fixture():
    f={n:'fixture\n' for n in v.FILES}
    f.update({'identity.txt':v.SOURCE+'\n'+v.TREE+'\n','limits.txt':v.LIMITS+'\n','engine.txt':'4.3.stable.official.77dcf97d8\n','host.log':'Ran 7 tests in 0.1s\nOK\n','host-optimized.log':'Ran 7 tests in 0.1s\nOK\n','ost43.log':'PASS OST43 exact masters: 43 tracks, 123.0s, 123 bytes\n','ost43-originals.json':json.dumps(dict(count=43,tracks=[dict(id=str(i),sha256='a'*64,channels=2,rate=44100) for i in range(43)])),'bake.log':'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n','atlas.log':'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+'a'*64+'\n','results.tsv':'\n'.join('PASS\t'+n+'\t'+m for n,m in v.SUITES)+'\n'})
    f.update({n+'-'+m+'.log':r+'\n' for (n,m),r in v.SUITES.items()})
    return f


class Admission(unittest.TestCase):
    def test_exact_metadata(self):
        run,jobs,art=records();self.assertEqual(v.metadata(run,jobs,art)['run_attempt'],2)
        for key,val in [('head_sha','0'*40),('status','queued'),('conclusion','failure'),('run_attempt',1)]:
            with self.subTest(key=key),self.assertRaises(ValueError):v.metadata({**run,key:val},jobs,art)
        for key,val in [('head_sha','0'*40),('run_attempt',1),('name','wrong')]:
            with self.subTest(key=key),self.assertRaises(ValueError):v.metadata(run,dict(total_count=1,jobs=[{**jobs['jobs'][0],key:val}]),art)
        for key,val in [('expired',True),('created_at','2026-12-15T08:59:59Z'),('name','wrong'),('digest','sha256:bad')]:
            with self.subTest(key=key),self.assertRaises(ValueError):v.metadata(run,jobs,dict(total_count=1,artifacts=[{**art['artifacts'][0],key:val}]))

    def test_archive_and_mutations(self):
        f=fixture()
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'evidence.zip';identity=v.metadata(*records())
            def write(values,duplicate=False):
                with zipfile.ZipFile(path,'w') as z:
                    for n,data in values.items():z.writestr(n,data)
                    if duplicate:
                        with warnings.catch_warnings():
                            warnings.simplefilter('ignore');z.writestr('results.tsv',values['results.tsv'])
                return dict(identity,size=path.stat().st_size,sha256=hashlib.sha256(path.read_bytes()).hexdigest())
            i=write(f);r=v.verify(path,i)
            self.assertEqual(r['suites'],4);self.assertFalse(any(r[k] for k in r if k.endswith('_approved')))
            with self.assertRaises(ValueError):v.verify(path,{**i,'sha256':'0'*64})
            for key,val in [('identity.txt','0'*40),('limits.txt','production approved'),('results.tsv','PASS\twrong'),('host.log','Ran 7 tests in 0.1s\nFAILED'),('import.log','SCRIPT ERROR: fixture'),('ost43-originals.json','{"count":0,"tracks":[]}'),('atlas.log','fixture'),('extra','fixture')]:
                with self.subTest(key=key),self.assertRaises(ValueError):v.verify(path,write({**f,key:val}))
            with self.assertRaises(ValueError):v.verify(path,write(f,True))


if __name__=='__main__':unittest.main()
