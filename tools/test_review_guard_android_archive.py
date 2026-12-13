"""Synthetic archive replay tests; no actual Android evidence."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import warnings
import zipfile

from review_guard_android_archive import APK, FRAMES, GENERATED, PKG, SOURCES, audit_archive, file_sha, manifest, unpack
import test_review_guard_android_visual as fixtures


class ArchiveTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.base=Path(cls.tmp.name)
        cls.source=cls.base/'source';cls.source.mkdir()
        cls.root=cls.base/'evidence';cls.root.mkdir()
        cls.zip=cls.base/'archive.zip'
        cls.paths=SOURCES|{'tests/android_guard_visual/runner.gd','tests/android_guard_visual/runner.tscn','scripts/ui/InfantryGuardFixture.gd'}
        for name in cls.paths:
            p=cls.source/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('fixture\n')
        for name in ('review_guard_android_visual.py','review_guard_android_tactical.py'):
            shutil.copyfile(Path(__file__).parent/name,cls.source/'tools'/name)
        (cls.source/'tests/android_guard_visual/runner.gd').write_text('EXACT_SOURCE_SHA\n')
        (cls.source/'tests/android_guard_visual/runner.tscn').write_text('res://tests/android_guard_visual/runner.gd\n')
        def git(*args):return subprocess.check_output(['git','-C',str(cls.source),*args],stderr=subprocess.DEVNULL).decode().strip()
        git('init');git('add','.');git('-c','user.name=Fixture','-c','user.email=fixture@example.invalid','commit','-m','fixture');cls.commit=git('rev-parse','HEAD')
        fixture=fixtures.AndroidAuditTests('test_valid');fixture.setUp();cls.addClassCleanup(fixture.doCleanups)
        fixture.report['source_commit']=cls.commit;fixture.commit=cls.commit;fixture.write()
        shutil.copytree(fixture.p,cls.root,dirs_exist_ok=True)
        (cls.root/'fixture.apk').unlink()
        apk=cls.root/'guard-visual-qa.apk'
        with zipfile.ZipFile(apk,'w') as z:z.writestr('lib/x86_64/libgodot_android.so',b'fixture')
        files={'source_commit.txt':cls.commit,'source.sha256':'\n'.join(file_sha(cls.source/p)+'  '+p for p in sorted(cls.paths)), 'generated.sha256':'\n'.join(hashlib.sha256(v).hexdigest()+'  '+k for k,v in [('qa_android_guard_visual/runner.gd',(cls.commit+'\n').encode()),('qa_android_guard_visual/runner.tscn',b'res://qa_android_guard_visual/runner.gd\n')]),'apk.sha256':file_sha(apk)+'  '+APK,'signing.txt':'Signer #1 certificate SHA-256 digest: '+'a'*64,'entries.txt':'lib/x86_64/libgodot_android.so\n','initial-packages.txt':'','install.txt':'Success\n','runtime-logcat.txt':'GUARD_ANDROID_VISUAL_PASS\n','collected.txt':'\n'.join(sorted(FRAMES|{'receipt.json'})),'missing.txt':'','collection-errors.txt':''}
        for n,v in files.items():(cls.root/n).write_text(v)
        report=subprocess.check_output(['python3','-B',str(cls.source/'tools/review_guard_android_visual.py'),str(cls.root),'--commit',cls.commit,'--apk',str(apk)],text=True)
        (cls.root/'independent-audit.json').write_text(report)

    def setUp(self):
        tmp=tempfile.TemporaryDirectory();self.addCleanup(tmp.cleanup);self.work=Path(tmp.name);self.root= self.work/'evidence';shutil.copytree(self.base/'evidence',self.root);self.zip=self.work/'artifact.zip'

    def pack(self, extra=None):
        with zipfile.ZipFile(self.zip,'w',compression=zipfile.ZIP_DEFLATED) as z:
            for p in self.root.rglob('*'):
                if p.is_file():z.write(p,p.relative_to(self.root).as_posix())
            if extra:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore');z.writestr(*extra)
        return file_sha(self.zip)

    def audit(self, sha=None, commit=None):
        actual=self.pack()
        return audit_archive(self.zip,sha or actual,self.source,commit or self.commit)

    def test_valid_replay(self):
        r=self.audit();self.assertEqual(r['frames'],115);self.assertEqual(r['source_commit'],self.commit);self.assertEqual(r['source_files'],len(self.paths));self.assertEqual(r['audit_contract'],'exact historical source only')
    def test_wrong_archive_digest(self):
        with self.assertRaisesRegex(ValueError,'archive SHA256'):self.audit(sha='0'*64)
    def test_wrong_commit(self):
        with self.assertRaisesRegex(ValueError,'source commit'):self.audit(commit='0'*40)
    def test_changed_source_manifest(self):
        p=self.root/'source.sha256';p.write_text('0'*64+p.read_text()[64:])
        with self.assertRaisesRegex(ValueError,'source hash mismatch'):self.audit()
    def test_generated_runner_mismatch(self):
        p=self.root/'generated.sha256';p.write_text('0'*64+p.read_text()[64:])
        with self.assertRaisesRegex(ValueError,'generated runner mismatch'):self.audit()
    def test_incomplete_manifest(self):
        p=self.root/'source.sha256';p.write_text('\n'.join(p.read_text().splitlines()[1:]))
        with self.assertRaisesRegex(ValueError,'incomplete SHA manifest'):self.audit()
    def test_duplicate_manifest(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):manifest(('a'*64+'  foo\n')*2,{'foo'})
    def test_traversal(self):
        self.pack(('../escape',b'bad'))
        with self.assertRaisesRegex(ValueError,'unsafe archive path'):unpack(self.zip,self.work/'out')
    def test_duplicate_member(self):
        self.pack(('source_commit.txt',b'bad'))
        with self.assertRaisesRegex(ValueError,'duplicate archive member'):unpack(self.zip,self.work/'out')
    def test_missing_frame(self):
        (self.root/'runtime/tactical/map_peer.png').unlink()
        with self.assertRaisesRegex(ValueError,'missing archive members'):self.audit()
    def test_unexpected_frame(self):
        (self.root/'runtime/f9_original.png').write_bytes(b'extra')
        with self.assertRaisesRegex(ValueError,'runtime archive inventory'):self.audit()
    def test_apk_tamper(self):
        with (self.root/'guard-visual-qa.apk').open('ab') as f:f.write(b'bad')
        with self.assertRaisesRegex(ValueError,'APK byte hash'):self.audit()
    def test_wrong_abi(self):
        p=self.root/'guard-visual-qa.apk'
        with zipfile.ZipFile(p,'a') as z:z.writestr('lib/arm64-v8a/libgodot_android.so',b'bad')
        (self.root/'apk.sha256').write_text(file_sha(p)+'  '+APK)
        with self.assertRaisesRegex(ValueError,'actual ABI'):self.audit()
    def test_log_failure_after_pass(self):
        (self.root/'runtime-logcat.txt').write_text('GUARD_ANDROID_VISUAL_PASS\nGUARD_ANDROID_VISUAL_FAIL')
        with self.assertRaisesRegex(ValueError,'runtime log'):self.audit()
    def test_collection_duplicate(self):
        p=self.root/'collected.txt';p.write_text(p.read_text()+'\nreceipt.json')
        with self.assertRaisesRegex(ValueError,'host collection'):self.audit()
    def test_report_tamper(self):
        p=self.root/'independent-audit.json';r=json.loads(p.read_text());r['frames']=114;p.write_text(json.dumps(r))
        with self.assertRaisesRegex(ValueError,'report differs'):self.audit()


if __name__=='__main__':unittest.main()
