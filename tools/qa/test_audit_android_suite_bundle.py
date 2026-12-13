"""Synthetic signed archives and cross-role contradiction controls."""
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

import audit_android_suite_bundle as suite
import test_audit_qa_apk_signatures as fixtures


class BundleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fixtures.SignatureTests.setUpClass()
        cls.apk = fixtures.SignatureTests().fixture()
        cls.apk_sha = suite.sha(cls.apk)

    def fixture(self, root, mutate=None):
        refs = {name: json.dumps({'kind': name}).encode() for name in suite.REFS}
        shared = {'source_commit.txt': 'a'*40+'\n', 'main-source.sha256': 'b'*64+'  project.godot\n',
                  'apk.sha256': self.apk_sha+'  '+suite.APK+'\n'}
        def ref(name):
            return {name: refs[name], name.replace('.json', '.sha256'): suite.sha(refs[name])+'  '+name+'\n'}
        def rec(schema, **kw):
            return json.dumps(dict(schema=schema, status='PASS', physical_phone=False, **kw))
        with zipfile.ZipFile(io.BytesIO(self.apk)) as z:
            entries = '\n'.join(z.namelist())+'\n'
        data = {'apk': dict(shared, **{suite.APK: self.apk}, **ref(suite.REFS[0]), **ref(suite.REFS[1])),
                'build': dict(shared, **{'apk.sha256': self.apk_sha+'  build/'+suite.APK+'\n', 'entries.txt': entries})}
        for mode in ('normal', 'offline'):
            data['menu-'+mode] = dict(shared, **{'network-mode.txt': mode+'\n', 'requested-cycles.txt': '3\n', 'frame-receipt.json': rec(1)})
            data['battle-'+mode] = dict(shared, **ref(suite.REFS[0]), **{'android/network-mode.txt': mode+'\n',
                'android/active-battle-receipt.json': rec(5, apk_sha256=self.apk_sha, network={'mode': mode})})
        data['pending'] = dict(shared, **ref(suite.REFS[1]), **{'android/pending-order-receipt.json': rec(4, apk_sha256=self.apk_sha, reference_sha256=suite.sha(refs[suite.REFS[1]]))})
        if mutate:
            mutate(data)
        for role, records in data.items():
            with zipfile.ZipFile(root/(role+'.zip'), 'w') as z:
                for n, raw in records.items():
                    z.writestr(n, raw)
        return root/'apk.zip', {role: root/(role+'.zip') for role in suite.ROLES}

    def run_case(self, mutate=None):
        with tempfile.TemporaryDirectory() as tmp:
            return suite.audit_suite(*self.fixture(Path(tmp), mutate))

    def test_complete(self):
        row = self.run_case()
        self.assertEqual(row['status'], 'PASS')
        self.assertEqual(row['apk_sha256'], self.apk_sha)
        self.assertEqual(len(row['archives']), 7)

    def test_source_mismatch(self):
        for role in suite.ROLES:
            with self.subTest(role=role), self.assertRaisesRegex(ValueError, 'Checkout/source manifest mismatch'):
                self.run_case(lambda d: d[role].update({'main-source.sha256': 'c'*64+'  project.godot\n'}))

    def test_swapped_mode(self):
        with self.assertRaisesRegex(ValueError, 'Menu mode mismatch'):
            self.run_case(lambda d: d['menu-offline'].update({'network-mode.txt': 'normal'}))
        with self.assertRaisesRegex(ValueError, 'Battle mode mismatch'):
            self.run_case(lambda d: d['battle-offline'].update({'android/network-mode.txt': 'normal'}))

    def test_reference_different_but_self_consistent(self):
        raw = b'{"other":1}'
        with self.assertRaisesRegex(ValueError, 'Battle reference differs'):
            self.run_case(lambda d: d['battle-normal'].update({'battle-reference.json': raw, 'battle-reference.sha256': suite.sha(raw)+'  battle-reference.json\n'}))

    def test_wrong_apk_digest(self):
        with self.assertRaisesRegex(ValueError, 'APK digest mismatch'):
            self.run_case(lambda d: d['pending'].update({'apk.sha256': '0'*64+'  '+suite.APK+'\n'}))

    def test_invalid_inventory(self):
        with self.assertRaisesRegex(ValueError, 'APK inventory differs'):
            self.run_case(lambda d: d['build'].update({'entries.txt': 'assets/other\n'}))
        with self.assertRaisesRegex(ValueError, 'Invalid ZIP inventory'):
            self.run_case(lambda d: d['build'].update({'../outside': b'bad'}))

    def test_source_manifest_rejects_duplicate_and_traversal(self):
        for raw in ('a'*64+'  ../other\n', ('a'*64+'  one\n')*2):
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError, 'Invalid or duplicate source path'):
                suite.source_manifest(raw.encode())

    def test_failed_receipt(self):
        with self.assertRaisesRegex(ValueError, 'Invalid receipt'):
            self.run_case(lambda d: d['menu-normal'].update({'frame-receipt.json': json.dumps(dict(schema=1, status='FAIL', physical_phone=False))}))

    def test_incomplete_or_repeated_roles(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk, paths = self.fixture(Path(tmp))
            with self.assertRaisesRegex(ValueError, 'Incomplete suite'):
                suite.audit_suite(apk, {k:v for k,v in paths.items() if k!='pending'})
            with self.assertRaisesRegex(ValueError, 'Repeated artifact path'):
                suite.audit_suite(apk, dict(paths, pending=paths['build']))


if __name__ == '__main__':
    unittest.main()
