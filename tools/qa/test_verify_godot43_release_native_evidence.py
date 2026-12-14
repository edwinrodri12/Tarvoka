import copy
import json
import os
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import verify_godot43_release_native_evidence as a


def elf(fill):
    raw=bytearray(256);raw[:7]=b'\x7fELF\x02\x01\x01';raw[-1]=fill
    struct.pack_into('<HHIQQQIHHHHHH',raw,16,3,183,1,0,64,0,0,64,56,1,0,0,0)
    struct.pack_into('<IIQQQQQQ',raw,64,1,5,0,0,0,len(raw),len(raw),16384)
    return bytes(raw)


class ReleaseEvidenceTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup);self.root=Path(temp.name)
        self.native=self.root/'native.zip';self.evidence=self.root/'evidence.zip'
        self.libs={a.GODOT:elf(1),a.STL:elf(2)};self.patch=b'fixture native patch'
        for key,val in [('LIBC',a.sha(self.libs[a.STL])),('PATCH',a.sha(self.patch))]:
            p=patch.object(a,key,val);p.start();self.addCleanup(p.stop)
        self.runrow=dict(id=a.RUN,head_sha=a.SOURCE,head_branch=a.BRANCH,path=a.WORKFLOW,event='push',status='completed',conclusion='success',run_attempt=1,repository={'id':a.REPO},head_repository={'id':a.REPO})
        src=dict(status='PASS',engine_commit=a.ENGINE,ndk='28.1.13356709',files={p:{'before':'fixture','after':'fixture2'} for p in ('platform/android/SCsub','platform/android/detect.py','platform/android/java/app/config.gradle')})
        self.rows={'tarvoka-qa-commit.txt':a.SOURCE,'native-build-command.txt':a.COMMAND,'native-backport.patch':self.patch,'native-backport-after-build.patch':self.patch,
                   'source-applied.json':json.dumps(dict(src,applied=True)),'source-dry-run.json':json.dumps(dict(src,applied=False)),
                   'changed-source-files.txt':'\n'.join(src['files']),'ndk-source.properties':'Pkg.Revision = 28.1.13356709',
                   'native-libraries.sha256':'\n'.join(a.sha(raw)+'  '+name for name,raw in self.libs.items()),
                   'native-alignment.json':json.dumps(dict(schema=1,status='PASS',abi='arm64-v8a',libraries={n:dict(sha256=a.sha(raw),bytes=len(raw),segments=a.segments(raw),passed=True) for n,raw in self.libs.items()}))}
        self.repack()

    def repack(self):
        for path,rows in ((self.native,self.libs),(self.evidence,self.rows)):
            with zipfile.ZipFile(path,'w') as z:
                for n,raw in rows.items():z.writestr(n,raw)
        self.artifacts={'artifacts':[dict(id=i,name=a.ROLES[role],digest='sha256:'+a.file_sha(path),expired=False,workflow_run=dict(id=a.RUN,head_sha=a.SOURCE,head_branch=a.BRANCH,repository_id=a.REPO,head_repository_id=a.REPO)) for i,(role,path) in enumerate((('native',self.native),('evidence',self.evidence)),1)]}

    def verify(self):return a.verify(self.runrow,self.artifacts,self.native,self.evidence)

    def test_exact_pin(self):
        row=self.verify();self.assertEqual(row['status'],'PASS');self.assertEqual(row['pin']['godot_sha256'],a.sha(self.libs[a.GODOT]));self.assertEqual(set(row['pin']),{'native_artifact_id','native_archive_sha256','evidence_artifact_id','evidence_archive_sha256','godot_sha256'})

    def test_run_and_artifact_provenance(self):
        for key,value in [('conclusion','failure'),('head_sha','wrong'),('run_attempt',2),('event','workflow_dispatch'),('head_repository',{'id':0})]:
            with self.assertRaisesRegex(ValueError,'release run'):a.metadata(dict(self.runrow,**{key:value}),self.artifacts)
        for key,value in [('expired',True),('workflow_run',dict(self.artifacts['artifacts'][0]['workflow_run'],head_sha='wrong'))]:
            bad=copy.deepcopy(self.artifacts);bad['artifacts'][0][key]=value
            with self.assertRaisesRegex(ValueError,'artifact provenance'):a.metadata(self.runrow,bad)
        bad=copy.deepcopy(self.artifacts);bad['artifacts'].append(bad['artifacts'][0]);
        with self.assertRaisesRegex(ValueError,'Ambiguous'):a.metadata(self.runrow,bad)

    def test_build_mode_and_patch(self):
        for key,value,reason in [('native-build-command.txt',a.COMMAND.replace('template_release','template_debug'),'build mode'),('native-backport-after-build.patch',b'changed','patch'),('ndk-source.properties','Pkg.Revision = 23','NDK version')]:
            old=self.rows[key];self.rows[key]=value;self.repack()
            with self.assertRaisesRegex(ValueError,reason):self.verify()
            self.rows[key]=old

    def test_actual_elf_receipt_not_just_declared_hash(self):
        row=json.loads(self.rows['native-alignment.json']);row['libraries'][a.GODOT]['segments'][0]['vaddr']=16384
        self.rows['native-alignment.json']=json.dumps(row);self.repack()
        with self.assertRaisesRegex(ValueError,'ELF receipt differs'):self.verify()

    def test_debug_and_wrong_archive_rejected(self):
        with patch.object(a,'DEBUG',a.sha(self.libs[a.GODOT])):
            with self.assertRaisesRegex(ValueError,'Debug engine'):self.verify()
        self.artifacts['artifacts'][0]['digest']='sha256:'+'0'*64
        with self.assertRaisesRegex(ValueError,'archive digest'):self.verify()


@unittest.skipUnless(os.environ.get('TARVOKA_NATIVE_DEBUG_ARCHIVE'),'Explicit actual debug ELF fixtures not provided')
class ActualDebugTests(unittest.TestCase):
    def test_actual_debug_elf_and_receipt(self):
        n=Path(os.environ['TARVOKA_NATIVE_DEBUG_ARCHIVE']);e=Path(os.environ['TARVOKA_NATIVE_DEBUG_EVIDENCE'])
        self.assertEqual(a.file_sha(n),'caa1a42b5d26470c4ed990fe955318beff7b160bd0ba245297243f00b9d950c4')
        self.assertEqual(a.file_sha(e),'958e4d86037e6dd21de5cdd4c1c8d00dbe4e07b24b06f8a6c3116ca7f7fea2dc')
        with zipfile.ZipFile(n) as z,zipfile.ZipFile(e) as q:
            receipt=json.loads(q.read('native-alignment.json'))
            for name,pin in ((a.GODOT,a.DEBUG),(a.STL,a.LIBC)):
                raw=z.read(name);self.assertEqual(a.sha(raw),pin);self.assertEqual(a.segments(raw),receipt['libraries'][name]['segments'])
            self.assertEqual(a.sha(q.read('native-backport.patch')),a.PATCH)
            self.assertNotEqual(q.read('tarvoka-qa-commit.txt').decode().strip(),a.SOURCE)
            self.assertNotIn('native-build-command.txt',q.namelist())


if __name__=='__main__':unittest.main()
