"""Synthetic ADB transport tests; not an Android or renderer test."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT=Path(__file__).resolve().parent/'guard_android_visual.sh'
# In repo the test lives one level above tools/qa.
if not SCRIPT.exists():SCRIPT=Path(__file__).resolve().parent/'qa'/'guard_android_visual.sh'
STATES=('original','candidate','warm','restored','warm_again','arm','mixed_full','mixed_restored','final')
EXPECTED={'receipt.json'}|{f'f{i}_{s}.png' for i in range(8) for s in STATES}|{'eight_original.png','eight_candidate.png','eight_restored.png'}
ADB='''#!/usr/bin/env bash
case "$*" in
  'shell getprop ro.product.cpu.abilist') echo x86_64;;
  'shell getprop ro.build.version.sdk') echo 33;;
  'install '*) echo Success;;
  'logcat -d -v brief')
    if [ "$MODE" = fail ]; then echo GUARD_ANDROID_VISUAL_FAIL; else echo GUARD_ANDROID_VISUAL_PASS; fi;;
  'exec-out screencap -p') printf 'screen';;
  'exec-out run-as '* )
    name="${@: -1}"; name="${name##*/}"
    if [ "$MODE" = fail ] && [ "$name" != f0_original.png ] && [ "$name" != f0_candidate.png ]; then
      if [ "$name" = f0_warm.png ]; then printf 'truncated'; fi
      echo 'missing or interrupted' >&2; exit 1
    fi
    if [ "$MODE" = incomplete ] && [ "$name" = f7_final.png ]; then exit 0; fi
    printf 'mock bytes of %s' "$name";;
  *) :;;
esac
'''

class HostCollectionTests(unittest.TestCase):
    def run_case(self,mode):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);bin_dir=root/'bin';bin_dir.mkdir()
            adb=bin_dir/'adb';adb.write_text(ADB);adb.chmod(0o755)
            audit=bin_dir/'python3';audit.write_text('#!/bin/sh\nprintf "MOCK AUDIT\\n"\n');audit.chmod(0o755)
            out=root/'artifacts/android_guard_visual';out.mkdir(parents=True)
            (out/'source_commit.txt').write_text('a'*40)
            # A stale capture must not survive a failed transfer.
            (out/'runtime').mkdir();(out/'runtime/f0_warm.png').write_text('stale')
            env=dict(os.environ,PATH=str(bin_dir)+os.pathsep+os.environ['PATH'],MODE=mode)
            run=subprocess.run(['bash',str(SCRIPT)],cwd=root,env=env,capture_output=True,text=True,timeout=30)
            return (run.returncode,set((out/'collected.txt').read_text().splitlines()),set((out/'missing.txt').read_text().splitlines()),{p.name for p in (out/'runtime').iterdir()},(out/'independent-audit.json').exists())
    def test_pass_collects_every_file_and_audits(self):
        code,got,missing,files,audited=self.run_case('pass')
        self.assertEqual(code,0);self.assertEqual(got,EXPECTED);self.assertFalse(missing);self.assertEqual(files,EXPECTED);self.assertTrue(audited)
    def test_fail_preserves_partial_evidence_without_passing(self):
        code,got,missing,files,audited=self.run_case('fail')
        self.assertNotEqual(code,0);self.assertEqual(got,{'f0_original.png','f0_candidate.png'});self.assertEqual(missing,EXPECTED-got);self.assertEqual(files,got);self.assertFalse(audited)
    def test_pass_marker_with_empty_file_still_fails(self):
        code,got,missing,files,audited=self.run_case('incomplete')
        self.assertNotEqual(code,0);self.assertEqual(missing,{'f7_final.png'});self.assertEqual(got,EXPECTED-missing);self.assertEqual(files,got);self.assertFalse(audited)

if __name__=='__main__':unittest.main()
