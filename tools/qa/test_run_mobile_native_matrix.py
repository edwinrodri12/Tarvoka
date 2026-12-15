#!/usr/bin/env python3
"""Host orchestration regressions with fixture runner, not real Godot execution."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import run_mobile_native_matrix as matrix

FIXTURE = '''import argparse, os, pathlib, sys
p=argparse.ArgumentParser()
p.add_argument('--project'); p.add_argument('--godot'); p.add_argument('--timeout')
p.add_argument('--renderer'); p.add_argument('--require-receipt', action='append', nargs=2)
p.add_argument('test'); a=p.parse_args()
name=pathlib.Path(a.test).stem
assert a.project==os.getcwd() and a.godot=='fixture-engine'
assert a.renderer in ('headless','gl_compatibility')
assert a.require_receipt and all(path==a.test for path,line in a.require_receipt)
if a.renderer=='gl_compatibility': assert os.environ['LIBGL_ALWAYS_SOFTWARE']=='1'
if name!='test_no_probe': print('PASS isolated QA profile probe')
for path,line in a.require_receipt:
    if name=='test_missing': print('prefix '+line)
    else: print(line)
if name=='test_error': print('SCRIPT ERROR: deliberate fixture')
if name=='test_graphics_error': print('ERROR: deliberate renderer fixture')
if name=='test_nonzero': sys.exit(7)
'''


class MatrixTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.project = self.root / 'project'
        (self.project / 'tools').mkdir(parents=True)
        (self.project / 'tests').mkdir()
        (self.project / 'tools/run_isolated_godot_qa.py').write_text(FIXTURE)
        self.out = self.root / 'evidence'

    def case(self, name, graphical=False):
        (self.project / ('tests/' + name + '.gd')).touch()
        return matrix.Case(name, ('PASS exact one', 'PASS exact two'),
                           'gl_compatibility' if graphical else 'headless', 1)

    def receipt(self):
        data = json.loads((self.out / 'matrix.json').read_text())
        for row in data['cases']:
            self.assertEqual(row['log_sha256'], hashlib.sha256((self.out / row['log']).read_bytes()).hexdigest())
        self.assertFalse((self.out / '.matrix.json.tmp').exists())
        return data

    def test_full_success_and_no_overwrite(self):
        cases = (self.case('test_first'), self.case('test_second'))
        self.assertEqual(matrix.run(self.project, 'fixture-engine', self.out, cases), 0)
        data = self.receipt()
        self.assertEqual((data['complete'], data['expected'], data['passed'], data['failed']), (True, 2, 2, 0))
        before = (self.out / 'matrix.json').read_bytes()
        with self.assertRaises(FileExistsError):
            matrix.run(self.project, 'fixture-engine', self.out, cases)
        self.assertEqual((self.out / 'matrix.json').read_bytes(), before)

    def test_failures_do_not_prevent_later_suites(self):
        cases = tuple(self.case(n) for n in ('test_nonzero', 'test_missing', 'test_no_probe', 'test_error', 'test_last'))
        self.assertEqual(matrix.run(self.project, 'fixture-engine', self.out, cases), 1)
        data = self.receipt()
        self.assertEqual((data['complete'], data['passed'], data['failed']), (True, 1, 4))
        self.assertEqual([r['reason'] for r in data['cases']], ['runner exit 7', 'missing receipt in retained log', 'missing isolation probe receipt', 'script failure in log', 'exact receipts and isolated runner passed'])

    def test_graphics_requires_isolated_renderer_and_retains_error_gate(self):
        cases = (self.case('test_graphics_error', True), self.case('test_a04_good', True))
        # A local fixture wrapper checks the Xvfb command without requiring X11.
        wrapper = self.root / 'xvfb-run'
        wrapper.write_text('#!/bin/sh\n[ "$1" = -a ] && [ "$2" = -s ] || exit 81\ncase "$3" in "-screen 0 1280x960x24"|"-screen 0 1280x720x24") ;; *) exit 82;; esac\nshift 3\nexec "$@"\n')
        wrapper.chmod(0o755)
        import os
        with patch.dict(os.environ, {'PATH': str(self.root) + os.pathsep + os.environ['PATH']}):
            self.assertEqual(matrix.run(self.project, 'fixture-engine', self.out, cases), 1)
        data = self.receipt()
        self.assertEqual([r['reason'] for r in data['cases']], ['graphics engine error in log', 'exact receipts and isolated runner passed'])
        self.assertEqual(data['cases'][1]['renderer'], 'gl_compatibility')

    def test_invalid_plan_refused_before_evidence(self):
        case = self.case('test_duplicate')
        for cases in ((case, case), (matrix.Case('test_missing_file', ('PASS yes',)),), (matrix.Case('test_duplicate', ('PASS yes\nPASS false',)),), (matrix.Case('test_duplicate', ('PASS yes',), timeout=0),)):
            with self.assertRaises(ValueError):
                matrix.run(self.project, 'fixture-engine', self.out, cases)
            self.assertFalse(self.out.exists())

    def test_launch_failure_does_not_suppress_later_suite(self):
        cases = (self.case('test_first'), self.case('test_second'))
        real = subprocess.Popen
        calls = 0

        def launch(*args, **kwargs):
            nonlocal calls
            calls += 1
            if calls == 1:
                raise OSError('fixture launch failure')
            return real(*args, **kwargs)

        with patch.object(matrix.subprocess, 'Popen', side_effect=launch):
            self.assertEqual(matrix.run(self.project, 'fixture-engine', self.out, cases), 1)
        data = self.receipt()
        self.assertEqual(len(data['cases']), 2)
        self.assertIn('launch error', data['cases'][0]['reason'])
        self.assertEqual(data['cases'][1]['status'], 'passed')

    def test_outer_timeout_retains_failure_and_kills_group(self):
        case = self.case('test_timeout')
        with patch.object(matrix.subprocess, 'Popen') as popen, patch.object(matrix.os, 'killpg') as kill:
            proc = popen.return_value
            proc.pid = 1234
            proc.wait.side_effect = [subprocess.TimeoutExpired('fixture', 32), -9]
            self.assertEqual(matrix.run(self.project, 'fixture-engine', self.out, (case,)), 1)
            kill.assert_called_once_with(1234, matrix.signal.SIGKILL)
        self.assertEqual(self.receipt()['cases'][0]['reason'], 'outer timeout')

    def test_production_inventory(self):
        self.assertEqual(len(matrix.CASES), 18)
        self.assertEqual(len({c.name for c in matrix.CASES}), 18)
        self.assertEqual(sum(c.renderer == 'gl_compatibility' for c in matrix.CASES), 4)


if __name__ == '__main__':
    unittest.main(verbosity=2)
