import contextlib
import io
from pathlib import Path
import tempfile
import unittest
from a06_qa_matrix import execute_matrix


class MatrixTests(unittest.TestCase):
    def test_continue_and_retain_failures(self):
        suites = [(f'tests/test_{i}.gd', 'PASS example') for i in range(5)]
        called = []
        def invoke(path, receipt):
            called.append(path)
            i = len(called)
            if i == 1:
                print('ERROR: leaked renderer resource')
                return 0
            if i == 2:
                raise RuntimeError('fixture failure')
            if i == 3:
                return 1
            if i == 4:
                print('WARNING: driver cannot enable V-Sync')
                return 0
            print(receipt)
            return 0
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            out = Path(folder)
            result = execute_matrix(suites, invoke, out)
            self.assertEqual(called, [p for p, _ in suites])
            self.assertEqual([r['passed'] for r in result], [False, False, False, True, True])
            self.assertTrue(result[0]['engine_error'])
            self.assertIn('RuntimeError', result[1]['exception'])
            self.assertIn('fixture failure', (out / 'test_1.log').read_text())
            self.assertEqual(len(list(out.glob('*.log'))), 5)

    def test_bool_exit_not_certified(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            result = execute_matrix([('tests/test_bool.gd', 'PASS example')], lambda *_: False, Path(folder))
            self.assertFalse(result[0]['passed'])

    def test_all_error_markers(self):
        markers = ['SCRIPT ERROR:', 'Parse Error:', 'Assertion failed', 'Import failed', 'ERROR:']
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            def invoke(path, _):
                print('  ' + markers[int(path[-4])])
                return 0
            result = execute_matrix([(f'tests/test_{i}.gd', 'PASS example') for i in range(len(markers))], invoke, Path(folder))
            self.assertTrue(all(r['engine_error'] and not r['passed'] for r in result))


if __name__ == '__main__':
    unittest.main()
