import copy
import hashlib
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile
import verify_focused_3d_receipts as v


def records():
    run=dict(repository=dict(id=v.REPO_ID,full_name=v.REPO),id=v.RUN,head_sha=v.HEAD,head_branch=v.BRANCH,name=v.WORKFLOW,event='push',status='completed',conclusion='success',run_attempt=2)
    job=dict(name='native',run_id=v.RUN,head_sha=v.HEAD,run_attempt=2,status='completed',conclusion='success',id=10,started_at='2026-12-15T07:00:00Z',completed_at='2026-12-15T07:20:00Z')
    artifact=dict(name=v.ARTIFACT,expired=False,workflow_run=dict(id=v.RUN,repository_id=v.REPO_ID,head_sha=v.HEAD),created_at='2026-12-15T07:19:00Z',id=20,size_in_bytes=500,digest='sha256:'+'a'*64)
    return run,dict(total_count=1,jobs=[job]),dict(total_count=1,artifacts=[artifact])


class Focused(unittest.TestCase):
    def test_metadata(self):
        run,jobs,art=records();self.assertEqual(v.metadata(run,jobs,art)['run_attempt'],2)
        for field,value in [('head_sha','0'*40),('conclusion','failure'),('run_attempt',1),('repository',dict(id=1,full_name=v.REPO))]:
            with self.subTest(field=field),self.assertRaises(ValueError):v.metadata({**run,field:value},jobs,art)
        for field,value in [('status','queued'),('name','other'),('run_attempt',1),('head_sha','0'*40)]:
            with self.subTest(field=field),self.assertRaises(ValueError):v.metadata(run,dict(total_count=1,jobs=[{**jobs['jobs'][0],field:value}]),art)
        for field,value in [('expired',True),('created_at','2026-12-15T06:50:00Z'),('created_at','2026-12-15T07:21:00Z'),('size_in_bytes',True),('name','other')]:
            with self.subTest(field=field),self.assertRaises(ValueError):v.metadata(run,jobs,dict(total_count=1,artifacts=[{**art['artifacts'][0],field:value}]))
    def test_archive_and_scope(self):
        files={n:'fixture\n' for n in v.FILES}
        files.update({'source_commit.txt':v.SOURCE+'\n','source_tree.txt':v.TREE+'\n','harness_commit.txt':v.HEAD+'\n','engine-version.txt':'4.3.stable.official.77dcf97d8\n','results.tsv':'\n'.join('PASS\t'+n for n in v.TESTS)+'\n','limits.txt':'Desktop native receipt regression only; no Android runtime, visual, physical or production approval\n','host-tests.log':'Ran 4 tests in 0.1s\nOK\n','host-tests-optimized.log':'Ran 4 tests in 0.2s\nOK\n','bake.log':'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n','atlas.log':'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+'a'*64+'\n'})
        files.update({n+'.log':r+'\n' for n,r in v.TESTS.items()})
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'fixture.zip';identity=v.metadata(*records())
            def write(values,duplicate=False):
                with zipfile.ZipFile(path,'w') as z:
                    for n,data in values.items():z.writestr(n,data)
                    if duplicate:
                        with warnings.catch_warnings():
                            warnings.simplefilter('ignore');z.writestr('results.tsv',values['results.tsv'])
                return dict(identity,archive_size=path.stat().st_size,archive_sha256=hashlib.sha256(path.read_bytes()).hexdigest())
            i=write(files);r=v.verify(path,i);self.assertEqual(r['suites'],5);self.assertFalse(r['production_approved'])
            with self.assertRaises(ValueError):v.verify(path,{**i,'archive_sha256':'0'*64})
            for key,value in [('source_commit.txt','0'*40),('results.tsv','PASS\tother'),('host-tests.log','Ran 4 tests in 0.1s\nFAILED'),('import.log','SCRIPT ERROR: failure'),('limits.txt','approved'),('test_android_3d_safe_receipt_identity.log','no receipt'),('extra','x')]:
                with self.subTest(key=key),self.assertRaises(ValueError):v.verify(path,write({**files,key:value}))
            with self.assertRaises(ValueError):v.verify(path,write(files,True))


if __name__=='__main__':unittest.main()
