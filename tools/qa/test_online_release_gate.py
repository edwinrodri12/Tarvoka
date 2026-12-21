import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from online_release_gate import Stage, run_stage, isolated_env, python_stages, native_stages, database_stages, main


class GateTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root = Path(self.folder.name)

    def stage(self, code, marker='PASS fixture', native=False, timeout=3):
        stage = Stage('fixture', (sys.executable, '-c', code), self.root, timeout, marker, native)
        return run_stage(stage, os.environ.copy(), self.root)

    def test_requires_exact_receipt(self):
        self.assertEqual(self.stage("print('PASS fixture')")['status'], 'passed')
        self.assertEqual(self.stage("print('prefix PASS fixture')")['status'], 'failed')
        self.assertEqual(self.stage("print('PASS fixture'); raise SystemExit(1)")['status'], 'failed')

    def test_native_error_and_timeout(self):
        self.assertEqual(self.stage("print('SCRIPT ERROR: unexpected'); print('PASS fixture')", native=True)['status'], 'failed')
        self.assertEqual(self.stage('import time; time.sleep(3)', timeout=.1)['reason'], 'TimeoutExpired')

    def test_unittest_count_and_status(self):
        self.assertEqual(self.stage("print('Ran 7 tests in 0.1s');print('OK')", 'Ran 7 tests')['status'], 'passed')
        self.assertEqual(self.stage("print('Ran 70 tests in 0.1s');print('OK')", 'Ran 7 tests')['status'], 'failed')
        self.assertEqual(self.stage("print('Ran 7 tests in 0.1s');print('FAILED')", 'Ran 7 tests')['status'], 'failed')

    def test_environment_isolation(self):
        with patch.dict(os.environ, {'PGHOST':'remote.invalid','PGSERVICE':'production','PGPASSWORD':'secret','PYTHONOPTIMIZE':'1'}):
            env = isolated_env(self.root)
        self.assertFalse(any(k.startswith('PG') for k in env))
        self.assertNotIn('PYTHONOPTIMIZE', env)
        self.assertTrue(Path(env['XDG_DATA_HOME']).is_relative_to(self.root))

    def test_plan_coverage_and_unique_names(self):
        p = python_stages(self.root)
        n = native_stages(self.root, self.root/'godot')
        d,j = database_stages(self.root, self.root/'psql', self.root/'godot')
        self.assertEqual((len(p),len(n),len(d)), (5,10,7))
        self.assertEqual(len({s.name for s in p+n+d+[j]}),23)
        self.assertIn('--persistent', j.command)
        self.assertIn('tests/online_battle_http_acceptance.py', next(s.command for s in n if s.name=='tactical-orders'))
        self.assertIn('test_online_pending_journal.gd', ' '.join(x for s in n for x in s.command))

    def test_selected_stage_report_and_no_native_claim(self):
        import json
        with patch('online_release_gate.python_stages', return_value=[Stage('single',(sys.executable,'-c',"print('PASS fixture')"),self.root,3,'PASS fixture')]):
            logs = self.root/'logs'
            self.assertEqual(main(['--root',str(self.root),'--stage','single','--log-dir',str(logs)]),0)
        report = json.loads((logs/'report.json').read_text())
        self.assertEqual(report['selected_stage'],'single')
        self.assertFalse(report['complete_scope'])
        self.assertEqual(len(report['stages']),1)


if __name__=='__main__': unittest.main(verbosity=2)
