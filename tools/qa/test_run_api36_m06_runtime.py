#!/usr/bin/env python3
"""Exercise the one-process emulator driver with isolated fake ADB/harness."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

DRIVER = Path(__file__).resolve().with_name('run_api36_m06_runtime.sh')
ADB = '''#!/bin/bash
case "$*" in
 'get-state') echo device;;
 'shell getprop sys.boot_completed') echo 1;;
 'shell getprop ro.build.version.sdk') echo "${FAKE_SDK:-36}";;
 'shell settings get secure navigation_mode') echo "${FAKE_NAV:-2}";;
 'shell getprop ro.product.cpu.abilist') echo "${FAKE_ABI:-x86_64,x86}";;
 'shell getconf PAGE_SIZE') echo "${FAKE_PAGE:-4096}";;
 'logcat -d -t 500') echo 'fake logcat';;
 *) exit 13;;
esac
'''
HARNESS = '''import json, os, sys
from pathlib import Path
Path(sys.argv[3]).mkdir(parents=True)
Path(sys.argv[3], 'args.json').write_text(json.dumps(sys.argv[1:]))
print('fake harness receipt')
sys.exit(int(os.environ.get('FAKE_TRIAL_EXIT','0')))
'''


class RuntimeDriverTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='m06 paths ')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.apk, self.harness, self.out = (self.root/x for x in ('apk directory', 'harness directory', 'evidence directory'))
        self.bin = self.root/'bin'
        for p in (self.apk, self.harness, self.bin):
            p.mkdir()
        (self.apk/'TARVOKA-playable-emulator-qa.apk').write_bytes(b'fake')
        (self.apk/'pending-reference.json').write_text('{}')
        (self.harness/'android_pending_order_trial.py').write_text(HARNESS)
        adb = self.bin/'adb'
        adb.write_text(ADB)
        adb.chmod(0o755)

    def run_driver(self, mode='hud', **overrides):
        env = {**os.environ, 'PATH':str(self.bin)+os.pathsep+os.environ['PATH'], **overrides}
        return subprocess.run(['bash',str(DRIVER),str(self.apk),str(self.harness),str(self.out),mode], env=env, capture_output=True, text=True)

    def test_both_modes_and_paths_with_spaces(self):
        import json
        for mode in ('hud','menu'):
            with self.subTest(mode=mode):
                self.out = self.root/('evidence '+mode)
                result = self.run_driver(mode)
                self.assertEqual(result.returncode,0,result.stderr)
                args = json.loads((self.out/'android/args.json').read_text())
                self.assertEqual(args[:3],[str(self.apk/'TARVOKA-playable-emulator-qa.apk'),str(self.apk/'pending-reference.json'),str(self.out/'android')])
                self.assertEqual(args[3:],['--cancel-with-edge','--expected-sdk','36','--safe-layout-proof']+(['--safe-menu-proof'] if mode=='menu' else []))
                self.assertEqual((self.out/'device/driver-exit.txt').read_text().strip(),'0')
                self.assertIn('fake harness receipt',(self.out/'device/trial.log').read_text())

    def test_wrong_device_properties_abort_before_harness(self):
        for key, value in [('FAKE_SDK','35'),('FAKE_NAV','0'),('FAKE_ABI','arm64-v8a'),('FAKE_PAGE','16384')]:
            with self.subTest(key=key):
                self.out = self.root/key
                result = self.run_driver(**{key:value})
                self.assertNotEqual(result.returncode,0)
                self.assertFalse((self.out/'android').exists())
                self.assertIn('fake logcat',(self.out/'device/failure-logcat.txt').read_text())
                self.assertNotEqual((self.out/'device/driver-exit.txt').read_text().strip(),'0')

    def test_harness_failure_propagates_through_tee(self):
        result = self.run_driver(FAKE_TRIAL_EXIT='17')
        self.assertEqual(result.returncode,17)
        self.assertEqual((self.out/'device/driver-exit.txt').read_text().strip(),'17')
        self.assertIn('fake harness receipt',(self.out/'device/trial.log').read_text())
        self.assertTrue((self.out/'device/failure-logcat.txt').is_file())

    def test_missing_apk_and_invalid_mode(self):
        (self.apk/'TARVOKA-playable-emulator-qa.apk').unlink()
        self.assertNotEqual(self.run_driver().returncode,0)
        self.assertFalse((self.out/'android').exists())
        self.assertEqual(self.run_driver('unsupported').returncode,2)

    def test_original_per_line_shell_loses_assignments(self):
        env = {k:v for k,v in os.environ.items() if k!='d'}
        self.assertEqual(subprocess.run(['sh','-c','d=/tmp/example'],env=env).returncode,0)
        self.assertEqual(subprocess.check_output(['sh','-c','printf %s "$d/device/sdk.txt"'],env=env,text=True),'/device/sdk.txt')


if __name__=='__main__':
    unittest.main(verbosity=2)
