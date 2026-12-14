"""Synthetic ADB transport tests; not an Android or renderer test."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / 'qa' / 'guard_android_visual.sh'
STATES = ('original','candidate','warm','restored','warm_again','arm','mixed_full','mixed_restored','final','terminal_attack','terminal_fallen','terminal_late','terminal_recovered')
EXPECTED = {'receipt.json'} | {f'f{i}_{s}.png' for i in range(8) for s in STATES} | {'eight_original.png','eight_candidate.png','eight_restored.png'} | {f'tactical/map_{s}.png' for s in ('original','active','restored','reactivated','final','peer','selected','selected_restored')}
ADB = '''#!/usr/bin/env bash
case "$*" in
  'shell getprop ro.product.cpu.abilist') echo x86_64;;
  'shell getprop ro.build.version.sdk') echo 33;;
  'shell pm list packages '*) if [ "$MODE" = preinstalled ]; then echo "package:${@: -1}"; fi;;
  'install '*) echo Success;;
  'shell settings put secure immersive_mode_confirmations confirmed') if [ "$MODE" = settingsfail ]; then echo 'settings failed' >&2; exit 1; fi;;
  'logcat -c') if [ "$MODE" = clearfail ]; then echo 'logcat clear failed' >&2; exit 1; fi;;
  'shell monkey '*) echo launched >> "$MOCK_ROOT/launched"; if [ "$MODE" = launchfail ]; then exit 1; fi;;
  'shell am force-stop '*) echo stopped >> "$MOCK_ROOT/stopped";;
  'logcat -d -v brief')
    n=0; if [ -f "$MOCK_ROOT/polls" ]; then n=$(cat "$MOCK_ROOT/polls"); fi
    echo $((n+1)) > "$MOCK_ROOT/polls"
    if [ "$MODE" = disconnect ] || { [ "$MODE" = transient ] && [ "$n" -eq 0 ]; }; then
      printf 'partial log'; echo disconnected >&2; exit 1
    fi
    if [ "$MODE" = fail ]; then echo GUARD_ANDROID_VISUAL_FAIL; else echo GUARD_ANDROID_VISUAL_PASS; fi;;
  'exec-out screencap -p') printf 'screen';;
  'exec-out run-as '* )
    name="${@: -1}"; name="${name##*/}"
    if [ "$MODE" = fail ] && [ "$name" != f0_original.png ] && [ "$name" != f0_candidate.png ]; then
      if [ "$name" = f0_warm.png ]; then printf 'truncated'; fi
      echo 'missing or interrupted' >&2; exit 1
    fi
    if [ "$MODE" = incomplete ] && [ "$name" = f7_final.png ]; then exit 0; fi
    if [ "$MODE" = budget ] && [ "$name" = f0_candidate.png ]; then /bin/sleep 5; fi
    if [ "$MODE" = terminalmissing ] && [ "$name" = f7_terminal_late.png ]; then exit 1; fi
    if [ "$MODE" = tacticalmissing ] && [ "$name" = map_peer.png ]; then exit 1; fi
    printf 'mock bytes of %s' "$name";;
  *) :;;
esac
exit 0
'''

class HostCollectionTests(unittest.TestCase):
    def run_case(self, mode):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); bin_dir = root/'bin'; bin_dir.mkdir()
            adb = bin_dir/'adb'; adb.write_text(ADB); adb.chmod(0o755)
            audit = bin_dir/'python3'
            audit.write_text('#!/bin/sh\nprintf "MOCK AUDIT\\n"\nif [ "$MODE" = auditfail ]; then echo "MOCK AUDIT TRACEBACK" >&2; exit 7; fi\n'); audit.chmod(0o755)
            sleep = bin_dir/'sleep'; sleep.write_text('#!/bin/sh\nexit 0\n'); sleep.chmod(0o755)
            out = root/'artifacts/android_guard_visual'; out.mkdir(parents=True)
            (out/'source_commit.txt').write_text('a'*40)
            (out/'runtime').mkdir(); (out/'runtime/f0_warm.png').write_text('stale')
            (out/'independent-audit.json').write_text('stale success')
            (out/'independent-audit.stderr.txt').write_text('stale error')
            (out/'launch.txt').write_text('stale launch')
            env = dict(os.environ, PATH=str(bin_dir)+os.pathsep+os.environ['PATH'], MODE=mode, MOCK_ROOT=str(root), TARVOKA_QA_COLLECTION_SECONDS="2" if mode=="budget" else "360")
            run = subprocess.run(['bash',str(SCRIPT)],cwd=root,env=env,capture_output=True,text=True,timeout=30)
            def read(name):
                path=out/name
                return path.read_text() if path.exists() else None
            return dict(code=run.returncode, launched=(root/'launched').exists(), startup=read('startup.txt'), launch=read('launch.txt'), audit_error=read('independent-audit.stderr.txt'), audit_failure=read('independent-audit.failed.txt'), got=set((out/'collected.txt').read_text().splitlines()), missing=set((out/'missing.txt').read_text().splitlines()), files={str(p.relative_to(out/'runtime')) for p in (out/'runtime').rglob('*') if p.is_file()}, audited=(out/'independent-audit.json').exists(), failed_audit=(out/'independent-audit.failed.txt').exists(), stopped=(root/'stopped').exists(), poll_errors=(out/'poll-errors.txt').read_text(), collection_errors=(out/'collection-errors.txt').read_text(), stdout=run.stdout, stderr=run.stderr)
    def test_pass_collects_every_file_and_audits(self):
        r=self.run_case('pass')
        self.assertEqual(r['code'],0,r); self.assertEqual(r['got'],EXPECTED); self.assertFalse(r['missing']); self.assertEqual(r['files'],EXPECTED); self.assertTrue(r['audited']); self.assertTrue(r['stopped'])
    def test_fail_preserves_partial_evidence_without_passing(self):
        r=self.run_case('fail')
        self.assertNotEqual(r['code'],0); self.assertEqual(r['got'],{'f0_original.png','f0_candidate.png'}); self.assertEqual(r['missing'],EXPECTED-r['got']); self.assertEqual(r['files'],r['got']); self.assertFalse(r['audited']); self.assertTrue(r['stopped'])
    def test_pass_marker_with_empty_file_still_fails(self):
        r=self.run_case('incomplete')
        self.assertNotEqual(r['code'],0); self.assertEqual(r['missing'],{'f7_final.png'}); self.assertEqual(r['got'],EXPECTED-r['missing']); self.assertEqual(r['files'],r['got']); self.assertFalse(r['audited'])
    def test_missing_terminal_capture_blocks_success(self):
        r=self.run_case('terminalmissing')
        self.assertNotEqual(r['code'],0); self.assertEqual(r['missing'],{'f7_terminal_late.png'}); self.assertEqual(r['got'],EXPECTED-r['missing']); self.assertFalse(r['audited'])
    def test_missing_tactical_capture_blocks_success(self):
        r=self.run_case("tacticalmissing")
        self.assertNotEqual(r["code"],0);self.assertEqual(r["missing"],{"tactical/map_peer.png"});self.assertFalse(r["audited"])
    def test_collection_deadline_preserves_partial_inventory(self):
        r=self.run_case('budget')
        self.assertNotEqual(r['code'],0); self.assertEqual(r['got'],{'receipt.json','f0_original.png'}); self.assertEqual(r['missing'],EXPECTED-r['got']); self.assertEqual(r['files'],r['got']); self.assertIn('collection deadline reached',r['collection_errors']); self.assertFalse(r['audited']); self.assertTrue(r['stopped'])
    def test_transient_disconnect_retries(self):
        r=self.run_case('transient')
        self.assertEqual(r['code'],0,r); self.assertIn('logcat failure 1',r['poll_errors']); self.assertTrue(r['audited']); self.assertTrue(r['stopped'])
    def test_persistent_disconnect_preserves_evidence(self):
        r=self.run_case('disconnect')
        self.assertNotEqual(r['code'],0); self.assertIn('logcat failure 3',r['poll_errors']); self.assertEqual(r['got'],EXPECTED); self.assertFalse(r['audited']); self.assertTrue(r['stopped'])
    def test_launch_failure_collects_and_stops(self):
        r=self.run_case('launchfail')
        self.assertNotEqual(r['code'],0); self.assertEqual(r['got'],EXPECTED); self.assertFalse(r['audited']); self.assertTrue(r['stopped'])
    def test_failed_audit_does_not_publish_success(self):
        r=self.run_case('auditfail')
        self.assertEqual(r['code'],7); self.assertFalse(r['audited']); self.assertTrue(r['failed_audit']); self.assertTrue(r['stopped'])
        self.assertIn('MOCK AUDIT TRACEBACK',r['audit_error']); self.assertIn('MOCK AUDIT TRACEBACK',r['stderr']); self.assertIn('Audit exit status: 7',r['audit_failure']); self.assertNotIn('stale',r['audit_error'])
    def test_settings_failure_collects_without_launch(self):
        r=self.run_case('settingsfail')
        self.assertNotEqual(r['code'],0); self.assertFalse(r['launched']); self.assertIsNone(r['launch']); self.assertFalse(r['audited']); self.assertEqual(r['got'],EXPECTED); self.assertTrue(r['stopped']); self.assertIn('settings failed',r['startup']); self.assertIsNone(r['audit_error'])
    def test_logcat_clear_failure_never_accepts_stale_pass(self):
        r=self.run_case('clearfail')
        self.assertNotEqual(r['code'],0); self.assertFalse(r['launched']); self.assertFalse(r['audited']); self.assertEqual(r['got'],EXPECTED); self.assertTrue(r['stopped']); self.assertIn('logcat clear failed',r['startup'])
    def test_preinstalled_app_not_stopped_or_reused(self):
        r=self.run_case('preinstalled')
        self.assertNotEqual(r['code'],0); self.assertFalse(r['audited']); self.assertFalse(r['stopped']); self.assertFalse(r['files'])

if __name__=='__main__': unittest.main()
