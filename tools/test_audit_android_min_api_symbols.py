import unittest

from audit_android_min_api_symbols import assess, bindings, version_providers

NEEDS = '''Version needs section '.gnu.version_r' contains 2 entries:
  000000: Version: 1  File: libc.so  Cnt: 1
  0x0020:   Name: LIBC  Flags: none  Version: 2
  0x0010: Version: 1  File: libdl.so  Cnt: 1
  0x0030:   Name: LIBC  Flags: none  Version: 3
'''
ROW = '1: 0000000000000000 0 FUNC GLOBAL DEFAULT UND foo@LIBC (2)'


class ApiSymbolTests(unittest.TestCase):
    def test_same_version_distinct_providers(self):
        self.assertEqual(version_providers(NEEDS), {2: ('libc.so', 'LIBC'), 3: ('libdl.so', 'LIBC')})
        self.assertEqual(bindings(ROW, version_providers(NEEDS), {'foo@LIBC'}, {'libc.so'}),
                         {'foo@LIBC': ('foo', 'LIBC', 'libc.so')})

    def test_wrong_provider_or_version_rejected(self):
        for providers, needed in [({2: ('libdl.so', 'LIBC')}, {'libc.so'}),
                                  ({2: ('libc.so', 'OTHER')}, {'libc.so'}),
                                  ({}, {'libc.so'})]:
            with self.subTest(providers=providers), self.assertRaises(ValueError):
                bindings(ROW, providers, {'foo@LIBC'}, needed)

    def test_missing_index_or_row_rejected(self):
        for row in ['', ROW.replace(' (2)', ''), ROW.replace('GLOBAL', 'WEAK'), ROW+'\n'+ROW]:
            with self.subTest(row=row), self.assertRaises(ValueError):
                bindings(row, version_providers(NEEDS), {'foo@LIBC'}, {'libc.so'})

    def test_name_and_version_are_independent(self):
        bound = {'foo@LIBC': ('foo', 'LIBC', 'libc.so')}
        r = assess(bound, {'libc.so': {('foo', '', True)}}, {'libc.so': {('foo', 'WRONG', True)}})[0]
        self.assertTrue(r['api21_name_available'])
        self.assertFalse(r['api23_exact_version_available'])
        r = assess(bound, {'libc.so': {('foo', 'LIBC', False)}}, {'libc.so': {('foo', 'LIBC', False)}})[0]
        self.assertFalse(r['api21_name_available'])
        self.assertTrue(r['api23_exact_version_available'])

    def test_duplicate_version_index_rejected(self):
        with self.assertRaisesRegex(ValueError, 'index'):
            version_providers(NEEDS.replace('Version: 3', 'Version: 2'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
