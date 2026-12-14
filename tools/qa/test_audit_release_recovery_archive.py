"""Synthetic adaptations of a pinned archived 4KiB PASS exercise the verifier.
These unit fixtures are never reported as actual 16KiB execution.
"""
import json
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
from audit_release_recovery_archive import audit,sha,PREFIX,PACKAGE
from android_release_process_recovery import requested_exit


@unittest.skipUnless(os.getenv('TARVOKA_RELEASE_4K_ARCHIVE') and os.getenv('TARVOKA_RELEASE_16K_ARCHIVE'),'Explicit immutable source fixtures required')
class RecoveryArchiveTests(unittest.TestCase):
    def setUp(self):
        source=Path(os.environ['TARVOKA_RELEASE_4K_ARCHIVE'])
        self.assertEqual(sha(source.read_bytes()),'e535e4e308af3e1a2c07bdde6b224f5316e8703068a4b32d2d989a503e0651ed')
        with zipfile.ZipFile(source) as z:self.rows={n:z.read(n) for n in z.namelist()}
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup);self.path=Path(temp.name)/'synthetic.zip'
        self.receipt=self.obj('active-battle-receipt.json')
        self.original=self.receipt['original_pid']
        self.active='8888'
        self.receipt['page_size_trial']['before'].update(page_size='16384',linker_compat='false',package_compat_disabled='true')
        self.receipt['page_size_trial']['after']=dict(self.receipt['page_size_trial']['before'])
        for when in ('before','after'):self.put('page-device-'+when+'.json',self.receipt['page_size_trial'][when])
        self.rows['scenario/requested-memory-mib.txt']=b'6144\n'
        self.rows['scenario/guest-memory-before.txt']=b'MemTotal: 6100000 kB\n'
        self.rows['SYNTHETIC-FIXTURE.txt']=b'Never evidence of actual 16KiB execution'

    def obj(self,n):return json.loads(self.rows[PREFIX+n])
    def put(self,n,v):self.rows[PREFIX+n]=json.dumps(v).encode()

    def memory(self,stage,dead=False):
        rows={}
        for key in (('meminfo','pressure') if dead else ('meminfo','pressure','process_status','oom_score_adj')):
            data=('synthetic '+key).encode()
            self.rows[PREFIX+'release-memory-'+stage+'-'+key+'.txt']=data
            rows[key]=dict(status='OK',sha256=sha(data),elapsed_seconds=.01)
        self.put('release-memory-'+stage+'.json',rows)

    def headroom(self):
        self.receipt['release_mode']='headroom'
        self.put('release-resume-pids.json',dict(original=self.original,resumed=self.original))
        for stage in ('before_home','before_resume','after_resume','after_frame'):self.memory(stage)

    def exit_info(self,reason='10 (USER REQUESTED)',subreason='24 (KILL BACKGROUND)'):
        return (f'timestamp=2026-12-14 00:00:00.000 pid={self.original} realUid=10213 packageUid=10213 definingUid=10213 user=0\n'
                f'process={PACKAGE} reason={reason} subreason={subreason} status=0\n').encode()

    def frame_copy(self,source,target):
        trace=self.obj(source+'-trace.json')
        for row in trace:
            old=row['file'];new=old.replace(source,target,1)
            self.rows[PREFIX+new]=self.rows[PREFIX+old]
            row.update(file=new,pid=self.active)
        self.put(target+'-trace.json',trace)
        self.rows[PREFIX+target+'.png']=self.rows[PREFIX+source+'.png']

    def loss(self):
        self.headroom();self.receipt['release_mode']='process-loss';self.memory('after_loss',True)
        before=('PID NAME\n1 init\n'+self.original+' '+PACKAGE+'\n').encode()
        after=b'PID NAME\n1 init\n'
        self.rows[PREFIX+'process-loss-before-ps.txt']=before
        self.rows[PREFIX+'process-loss-ps-01.txt']=after
        request=dict(status='PASS',package=PACKAGE,original_pid=self.original,method='am kill --user 0',command_output='',samples=[dict(file='process-loss-ps-01.txt',sha256=sha(after),pids=[])])
        self.put('process-loss-request.json',request)
        self.frame_copy('cold-home','loss-home')
        self.frame_copy('battle-resumed','battle-restored-after-process-loss')
        rows=self.obj('battle-second-trace.json')
        for row in rows:row['pid']=self.active
        self.put('battle-second-trace.json',rows)
        self.receipt['process_loss_trial']=dict(**request,restarted_pid=self.active,restored_frame_sha256=sha(self.rows[PREFIX+'battle-restored-after-process-loss.png']))
        self.rows[PREFIX+'page-final-exit-info.txt']=self.exit_info()
        for name in ('loss-dead-auto','loss-dead-manual','loss-home-auto','loss-home-manual'):
            raw=self.rows[PREFIX+'first-auto.json'];self.rows[PREFIX+name+'.json']=raw
            self.receipt['checkpoints'][name]=sha(raw)

    def verify(self,mode):
        self.put('active-battle-receipt.json',self.receipt)
        with zipfile.ZipFile(self.path,'w',compression=zipfile.ZIP_DEFLATED) as z:
            for n,v in self.rows.items():z.writestr(n,v)
        return audit(self.path,sha(self.path.read_bytes()),mode)

    def test_synthetic_headroom_and_memory_tamper(self):
        self.headroom()
        row=self.verify('headroom')
        self.assertEqual((row['save_hashes'],row['memory_hashes'],row['diagnostic_hashes']),(10,16,16))
        self.assertTrue(row['exact_restored_frame'])
        self.rows[PREFIX+'release-memory-before_home-meminfo.txt']=b'changed'
        with self.assertRaisesRegex(ValueError,'Memory hash'):self.verify('headroom')

    def test_synthetic_process_loss_and_wrong_exit_reason(self):
        self.loss()
        row=self.verify('process-loss')
        self.assertEqual((row['save_hashes'],row['memory_hashes'],row['diagnostic_hashes']),(14,18,12))
        self.assertEqual(row['requested_exit'],dict(pid=self.original,reason=10,subreason=24))
        self.rows[PREFIX+'page-final-exit-info.txt']=self.exit_info('3 (LOW_MEMORY)','0 (UNKNOWN)')
        with self.assertRaisesRegex(ValueError,'requested background exit'):self.verify('process-loss')

    def test_original_real_failures_do_not_satisfy_controlled_exit(self):
        for key,pid in [('TARVOKA_RELEASE_4K_ARCHIVE','4674'),('TARVOKA_RELEASE_16K_ARCHIVE','4935')]:
            path=Path(os.environ[key])
            with zipfile.ZipFile(path) as z:
                with self.assertRaisesRegex(ValueError,'requested background exit'):
                    requested_exit(z.read(PREFIX+'page-final-exit-info.txt').decode(),pid)
        path=Path(os.environ['TARVOKA_RELEASE_4K_ARCHIVE'])
        with self.assertRaisesRegex(ValueError,'exact mode PASS'):audit(path,sha(path.read_bytes()),'headroom')
