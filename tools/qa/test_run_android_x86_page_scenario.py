"""Host safety guards only. No emulator or SDK commands are executed."""
import hashlib
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT=Path(__file__).with_name('run_android_x86_page_scenario.sh')


class ScenarioGuardTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.apk=self.root/'test.apk';self.ref=self.root/'ref.json';self.out=self.root/'evidence'
        self.apk.write_bytes(b'fake APK');self.ref.write_bytes(b'fake reference')
        self.pin=hashlib.sha256(self.apk.read_bytes()).hexdigest()
        self.env={k:v for k,v in os.environ.items() if k not in ('GITHUB_ACTIONS','RUNNER_ENVIRONMENT','RUNNER_TEMP','ANDROID_HOME','ANDROID_SERIAL')}
        self.args=['control-4k',str(self.apk),str(self.ref),self.pin,str(self.out)]

    def ci(self):
        self.env.update(GITHUB_ACTIONS='true',RUNNER_ENVIRONMENT='github-hosted',RUNNER_TEMP=str(self.root),ANDROID_HOME=str(self.root))

    def refused(self,message,args=None):
        proc=subprocess.run(['bash',str(SCRIPT),*(self.args if args is None else args)],env=self.env,capture_output=True,text=True,timeout=5)
        self.assertEqual(proc.returncode,2,proc.stdout+proc.stderr)
        self.assertIn(message,proc.stderr)
        self.assertFalse(self.out.exists())

    def test_syntax(self):
        subprocess.run(['bash','-n',str(SCRIPT)],check=True,timeout=5)

    def test_non_ci_and_self_hosted_refused(self):
        self.refused('requires disposable')
        self.ci();self.env['RUNNER_ENVIRONMENT']='self-hosted';self.refused('requires disposable')

    def test_missing_sdk_and_preselected_device(self):
        self.ci();self.env.pop('ANDROID_HOME');self.refused('missing runner')
        self.ci();self.env['ANDROID_SERIAL']='emulator-5554';self.refused('preselected device')

    def test_invalid_arguments(self):
        self.ci();self.refused('usage',[])
        self.args[0]='unknown';self.refused('unknown scenario')
        self.args[0]='backport-16k';self.args[3]='bad';self.refused('invalid SHA-256')

    def test_wrong_hashes_before_device_operations(self):
        self.ci();self.args[3]='0'*64;self.refused('APK SHA-256 differs')
        self.args[3]=self.pin;self.refused('reference SHA-256 mismatch')


if __name__=='__main__':unittest.main()
