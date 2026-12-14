import json
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
from audit_release_runtime_archive import audit,process_loss,sha,PREFIX

PKG='com.edwinrodri12.tarvoka.releaseqa'
PID='4935'


@unittest.skipUnless(os.getenv('TARVOKA_RELEASE_4K_ARCHIVE') and os.getenv('TARVOKA_RELEASE_16K_ARCHIVE'),'Exact release archives required')
class ArchiveTests(unittest.TestCase):
    def setUp(self):
        self.good=Path(os.environ['TARVOKA_RELEASE_4K_ARCHIVE'])
        self.failed=Path(os.environ['TARVOKA_RELEASE_16K_ARCHIVE'])

    def test_actual_runtime_pass(self):
        row=audit(self.good,'4k')
        self.assertEqual((row['runtime_status'],row['save_hashes'],row['diagnostic_hashes']),('PASS',10,16))
        self.assertEqual((row['original_pid'],row['cold_pid']),('4674','5736'))
        self.assertTrue(row['exact_restored_frame'])

    def test_actual_lmk_failure_not_reclassified(self):
        row=audit(self.failed,'16k')
        self.assertEqual((row['evidence_status'],row['runtime_status'],row['save_hashes'],row['diagnostic_hashes']),('PASS','FAIL',2,8))
        self.assertEqual(row['process_loss']['restarted_pid'],'6565')
        self.assertEqual(row['process_loss']['rss_kib'],362284)

    def test_refuse_wrong_pid_reason_or_order(self):
        with zipfile.ZipFile(self.failed) as z:
            log=z.read(PREFIX+'final-logcat.txt').decode()
            info=z.read(PREFIX+'page-final-exit-info.txt').decode()
        for a,b,p in ((log,info,'4936'),(log,info.replace('LOW_MEMORY','OTHER'),PID),
                      (log.replace('Kill \x27'+PKG+'\x27 (4935)','Kill \x27'+PKG+'\x27 (4936)'),info,PID)):
            with self.assertRaises(ValueError):process_loss(a,b,p)

    def mutate(self,source,name,change,scenario,message):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'changed.zip'
            with zipfile.ZipFile(source) as z,zipfile.ZipFile(path,'w',compression=zipfile.ZIP_DEFLATED) as out:
                for n in z.namelist():
                    raw=z.read(n)
                    out.writestr(n,change(raw) if n==PREFIX+name else raw)
            with self.assertRaisesRegex(ValueError,message):audit(path,scenario,sha(path.read_bytes()))

    def test_tampered_save_refused(self):
        self.mutate(self.good,'resume-auto.json',lambda raw:raw+b' ','4k','Actual save bytes differ')

    def test_tampered_diagnostics_refused(self):
        self.mutate(self.failed,'probe-before_home-logcat.txt',lambda raw:raw+b'\n','16k','Diagnostic hash mismatch')

    def test_wrong_external_pin(self):
        with self.assertRaisesRegex(ValueError,'Archive SHA'):audit(self.good,'16k')
