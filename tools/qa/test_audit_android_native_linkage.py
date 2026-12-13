import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import audit_android_native_linkage as qa


def imp(bind='GLOBAL'):
    return ('FUNC', bind, 'DEFAULT', 'UND')


def exp(visibility='DEFAULT'):
    return ('FUNC', 'GLOBAL', visibility, '12')


class NativeLinkageTests(unittest.TestCase):
    def fixture(self):
        old = ({'_Zold': imp(), 'weak': imp('WEAK')}, {'_Zold': exp()})
        new = ({'_Znew': imp(), 'weak': imp('WEAK')},
               {'_Znew': exp(), **{n: imp() for n in qa.EXPECTED_NEW}})
        return old, new

    def test_expected_imports_and_matched_cpp(self):
        old, new = self.fixture()
        row = qa.compare(old, new)
        self.assertEqual(row['added_platform_imports'], sorted(qa.EXPECTED_NEW))
        self.assertEqual(row['new_godot_imports_resolved_by_cpp'], ['_Znew'])
        self.assertEqual(row['new']['godot_imports_resolved_by_cpp'], 1)

    def test_missing_and_hidden_cpp_export(self):
        for hidden in (False, True):
            old, new = self.fixture()
            if hidden:
                new[1]['_Znew'] = exp('HIDDEN')
            else:
                del new[1]['_Znew']
            with self.subTest(hidden=hidden), self.assertRaisesRegex(ValueError, 'Unresolved strong C'):
                qa.compare(old, new)

    def test_platform_and_weak_drift(self):
        old, new = self.fixture()
        new[1]['unapproved@LIBC'] = imp()
        with self.assertRaisesRegex(ValueError, 'external import inventory'):
            qa.compare(old, new)
        del new[1]['unapproved@LIBC']
        new[0]['unknown_weak'] = imp('WEAK')
        with self.assertRaisesRegex(ValueError, 'Weak import inventory'):
            qa.compare(old, new)

    def test_default_and_nondefault_symbol_versions(self):
        row = {'alpha@@LIBC': exp(), 'beta@LIBC': exp(), 'hidden': exp('HIDDEN')}
        self.assertEqual(qa.exports(row), {'alpha', 'alpha@LIBC', 'beta@LIBC'})

    def test_readelf_parser_rejects_duplicate_and_truncated_rows(self):
        row = '1: 00000000 0 FUNC GLOBAL DEFAULT UND a@LIBC (2)'
        self.assertEqual(qa.parse_symbols(row), {'a@LIBC': imp()})
        for bad in (row+'\n'+row, '2: 0000 0', ''):
            with self.assertRaises(ValueError):
                qa.parse_symbols(bad)

    def test_stub_requires_aarch64_and_all_new_symbols(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/'libc.so'
            path.write_bytes(b'stub')
            provided = {n.replace('@','@@'): exp() for n in qa.EXPECTED_NEW}
            with patch.object(qa.subprocess, 'check_output', return_value='  Machine: AArch64\n'), patch.object(qa, 'symbols', return_value=provided):
                self.assertEqual(qa.check_stubs(path, qa.EXPECTED_NEW)['checked'], sorted(qa.EXPECTED_NEW))
                provided.pop(next(iter(provided)))
                with self.assertRaisesRegex(ValueError, 'absent from stub'):
                    qa.check_stubs(path, qa.EXPECTED_NEW)
            with patch.object(qa.subprocess, 'check_output', return_value='  Machine: x86-64\n'):
                with self.assertRaisesRegex(ValueError, 'Wrong stub architecture'):
                    qa.check_stubs(path, qa.EXPECTED_NEW)


if __name__ == '__main__':
    unittest.main()
