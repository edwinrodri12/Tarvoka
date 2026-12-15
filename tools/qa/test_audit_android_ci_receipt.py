"""Synthetic CI receipt controls. These fixtures are not CI outputs."""
import io
import json
import unittest
import zipfile

import audit_android_ci_receipt as ci


class ReceiptTests(unittest.TestCase):
    def fixture(self):
        return {name: b'{"status":"PASS"}\n' if '-menu-' in name else
                {'status': 'PASS', 'taps': 8, 'frames': {'launch': {'sha256': 'a'*64}}}
                for name in ci.REPORTS}

    def compare(self, mutate=None):
        wanted = self.fixture()
        entries = {n: value if isinstance(value, bytes) else
                   json.dumps(dict(value, scope='Synthetic fixture only')).encode()
                   for n,value in wanted.items()}
        if mutate:
            mutate(entries)
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, 'w') as z:
            for name, raw in entries.items():
                z.writestr(name, raw)
        with zipfile.ZipFile(stream) as z:
            return ci.compare_receipts(z, wanted)

    def test_complete(self):
        self.assertEqual(set(self.compare()), ci.REPORTS)

    def test_missing_and_extra(self):
        for mutate in (lambda e: e.pop('replay.json'), lambda e: e.update({'extra.json': b'{}'})):
            with self.assertRaisesRegex(ValueError, 'receipt inventory'):
                self.compare(mutate)

    def test_visual_report_byte_mismatch(self):
        with self.assertRaisesRegex(ValueError, 'visual receipt differs'):
            self.compare(lambda e: e.update({'normal-menu-identity.json': b'{"status": "PASS"}\n'}))

    def test_wrong_replay_values(self):
        for before,after in ((b'"taps": 8', b'"taps": 9'), (b'"taps": 8', b'"taps": 8.0'),
                             (b'"status": "PASS"', b'"status": "FAIL"'), (b'a'*64, b'b'*64)):
            with self.subTest(after=after), self.assertRaisesRegex(ValueError, 'CI replay differs'):
                self.compare(lambda e: e.update({'active-battle-normal.json': e['active-battle-normal.json'].replace(before, after)}))

    def test_scope_required(self):
        with self.assertRaisesRegex(ValueError, 'Missing CI scope'):
            self.compare(lambda e: e.update({'replay.json': b'{"status":"PASS"}'}))

    def test_duplicate_json_keys_and_nonfinite(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate JSON key'):
            self.compare(lambda e: e.update({'replay.json': b'{"status":"FAIL","status":"PASS"}'}))
        with self.assertRaisesRegex(ValueError, 'Non-finite JSON constant'):
            self.compare(lambda e: e.update({'replay.json': b'{"value":NaN}'}))

    def test_actual_saved_bytes_not_receipt_only(self):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, 'w') as z:
            z.writestr('android/first-auto.json', b'{"turn":1}')
        with zipfile.ZipFile(stream) as z:
            self.assertEqual(ci.digests(z, {'first':'first-auto'}), {'first':ci.sha(b'{"turn":1}')})


if __name__ == '__main__':
    unittest.main()
