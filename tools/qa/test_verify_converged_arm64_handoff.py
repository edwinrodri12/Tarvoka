"""Fixture-only tests of the ARM64 handoff; no device or release approval."""
import copy
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile

import verify_converged_arm64_handoff as g

HEAD = 'a'*40
RUN = 123
JOB = 456
REPO_ID = 789


def records():
    run = dict(id=RUN, head_sha=HEAD, head_branch='qa', name='test', event='push', status='completed', conclusion='success', run_attempt=2, repository=dict(id=REPO_ID, full_name=g.REPO))
    job = dict(id=JOB, run_id=RUN, head_sha=HEAD, run_attempt=2, status='completed', conclusion='success', name='build', started_at='2026-12-15T07:00:00Z', completed_at='2026-12-15T07:20:00Z')
    artifact = dict(id=1, name='apk', expired=False, workflow_run=dict(id=RUN, head_sha=HEAD, repository_id=REPO_ID), size_in_bytes=123, digest='sha256:'+'c'*64, created_at='2026-12-15T07:19:00Z')
    return run, dict(total_count=1,jobs=[job]), dict(total_count=1,artifacts=[artifact])


def check_run(run,jobs):
    return g.run_jobs(run,jobs,run_id=RUN,head=HEAD,branch='qa',name='test',expected_jobs=['build'],repository_id=REPO_ID)


class Handoff(unittest.TestCase):
    def test_marker(self):
        m=dict(schema=1,source_commit=g.admission.SOURCE,source_tree=g.admission.TREE,build_run=1,build_harness='a'*40,runtime_run=2,runtime_harness='b'*40)
        g.check_marker(m)
        for patch in (dict(schema=True),dict(source_tree='0'*40),dict(runtime_run=1),dict(build_run=True),dict(runtime_harness='a'*40),dict(extra=1),dict(build_harness='main')):
            with self.subTest(patch=patch),self.assertRaises(ValueError):g.check_marker({**m,**patch})

    def test_metadata_and_attempt(self):
        run,jobs,arts=records();j=check_run(run,jobs)['build'];row=g.artifact(arts,'apk',run,j)
        self.assertEqual(row,dict(artifact_id=1,archive_size=123,archive_sha256='c'*64,job_id=JOB,run_attempt=2))
        for field,value in [('conclusion','failure'),('head_sha','b'*40),('head_branch','main'),('run_attempt',1),('repository',dict(id=99,full_name=g.REPO))]:
            with self.subTest(field=field),self.assertRaises(ValueError):check_run({**run,field:value},jobs)
        for field,value in [('run_attempt',1),('name','other'),('head_sha','b'*40),('completed_at','2026-12-15T06:00:00Z'),('status','queued')]:
            with self.subTest(field=field),self.assertRaises(ValueError):check_run(run,dict(total_count=1,jobs=[{**j,field:value}]))
        with self.assertRaises(ValueError):check_run(run,dict(total_count=2,jobs=[j]))
        for field,value in [('expired',True),('created_at','2026-12-15T06:59:59Z'),('created_at','2026-12-15T07:20:01Z'),('digest','sha256:bad'),('size_in_bytes',True),('workflow_run',dict(id=999,head_sha=HEAD,repository_id=REPO_ID))]:
            with self.subTest(field=field),self.assertRaises(ValueError):g.artifact(dict(total_count=1,artifacts=[{**arts['artifacts'][0],field:value}]),'apk',run,j)
        with self.assertRaises(ValueError):g.artifact(dict(total_count=2,artifacts=arts['artifacts']*2),'apk',run,j)

    def test_runtime_archive_and_semantic_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);archive=root/'evidence.zip'
            admitted={'apk_sha256':'a'*64};expected={'build_run':123}
            report=dict(status='CALIBRATION_REPLAYED_NOT_CERTIFIED',**dict.fromkeys(g.FALSE_FLAGS,False))
            encode=lambda v:json.dumps(v).encode()
            files={'runtime-input.json':encode(expected),'admission.json':encode(admitted),'android/admission.json':encode(admitted),'calibration-replay.json':encode(report),'pinned-git-dependencies.json':encode({g.LEGACY:'present'}),'device/driver-exit.txt':b'0\n'}
            def create(rows,duplicate=None):
                with zipfile.ZipFile(archive,'w') as z:
                    for name,data in rows.items():z.writestr(name,data)
                    if duplicate:
                        with warnings.catch_warnings():
                            warnings.simplefilter('ignore',UserWarning);z.writestr(duplicate,b'changed')
                return dict(archive_size=archive.stat().st_size,archive_sha256=g.admission.file_sha(archive))
            row=create(files);out=root/'unpacked';g.unpack_runtime(archive,row,out)
            self.assertEqual(g.verify_trial(out,'pending',admitted,expected,lambda _:report)['status'],report['status'])
            for name,value in [('runtime-input.json',encode({'build_run':222})),('android/admission.json',encode({'apk_sha256':'b'*64})),('pinned-git-dependencies.json',b'{}'),('device/driver-exit.txt',b'1'),('calibration-replay.json',encode({**report,'production_approved':True}))]:
                p=out/name;old=p.read_bytes();p.write_bytes(value)
                with self.subTest(name=name),self.assertRaises(ValueError):g.verify_trial(out,'pending',admitted,expected,lambda _:report)
                p.write_bytes(old)
            with self.assertRaises(ValueError):g.verify_trial(out,'active',admitted,expected,lambda _:report)
            with self.assertRaises(ValueError):g.verify_trial(out,'pending',admitted,expected,lambda _:dict(report,physical_device_approved=True))
            with self.assertRaises(ValueError):g.unpack_runtime(archive,{**row,'archive_sha256':'0'*64},root/'bad-hash')
            for i,name in enumerate(('../unsafe','extra.txt','runtime-input.json/child','android')):
                row=create({**files,name:b'bad'})
                with self.subTest(name=name),self.assertRaises((ValueError,OSError)):g.unpack_runtime(archive,row,root/f'bad-{i}')
            row=create(files,'runtime-input.json')
            with self.assertRaises(ValueError):g.unpack_runtime(archive,row,root/'dup')


if __name__=='__main__':unittest.main()
