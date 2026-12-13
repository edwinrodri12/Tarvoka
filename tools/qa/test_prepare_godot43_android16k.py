"""Source transformation and transaction-boundary fixtures; no native build."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import prepare_godot43_android16k as qa

D, S, G = qa.BLOBS
FIXTURES = {
    D: b'def get_ndk_version():\n    return "23.2.8568313"\n\n    env.Append(LINKFLAGS="-Wl,--gc-sections -Wl,--no-undefined -Wl,-z,now".split())\n',
    S: (qa.OLD_STL + '\n').encode(),
    G: b"    ndkVersion         : '23.2.8568313',\n    targetSdk          : 34,\n",
}


class BackportTests(unittest.TestCase):
    def fixture(self, root):
        for name, raw in FIXTURES.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)

    def call(self, root, apply=False, dirty=False, commit=qa.COMMIT, expected=None):
        with patch.object(qa, 'BLOBS', expected or {n: qa.blob(v) for n,v in FIXTURES.items()}), \
             patch.object(qa, 'git', side_effect=[str(root), commit, 'M tracked' if dirty else '']):
            return qa.prepare(root, apply)

    def test_minimal_transform(self):
        out = qa.transform(D, FIXTURES[D])
        self.assertIn(qa.NDK.encode(), out)
        self.assertIn(b'max-page-size=16384', out)
        self.assertIn(b'if env["arch"] in ("arm64", "x86_64"):', out)
        self.assertIn(b'/sysroot/usr/lib/', qa.transform(S, FIXTURES[S]))
        self.assertIn(b'targetSdk          : 34', qa.transform(G, FIXTURES[G]))

    def test_dry_run_and_apply(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp); self.fixture(root)
            dry = self.call(root)
            self.assertFalse(dry['applied'])
            self.assertEqual({n:(root/n).read_bytes() for n in FIXTURES}, FIXTURES)
            actual = self.call(root, True)
            self.assertTrue(actual['applied'])
            self.assertEqual(actual['files'], dry['files'])
            self.assertEqual({n:qa.blob((root/n).read_bytes()) for n in FIXTURES}, {n:v['after'] for n,v in dry['files'].items()})

    def test_dirty_or_wrong_source_never_written(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp); self.fixture(root)
            for kw in (dict(dirty=True), dict(commit='0'*40), dict(expected={n:'0'*40 for n in FIXTURES})):
                with self.subTest(kw=kw), self.assertRaises(ValueError): self.call(root, True, **kw)
                self.assertEqual({n:(root/n).read_bytes() for n in FIXTURES}, FIXTURES)

    def test_no_partial_patch_on_missing_anchor(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp); self.fixture(root)
            (root/G).write_bytes(b'not expected')
            expected = {n:qa.blob((root/n).read_bytes()) for n in FIXTURES}
            with self.assertRaisesRegex(ValueError, 'source anchor'): self.call(root, True, expected=expected)
            self.assertEqual((root/D).read_bytes(), FIXTURES[D])
            self.assertEqual((root/S).read_bytes(), FIXTURES[S])

    def test_repeated_anchor_and_second_application_fail(self):
        with self.assertRaises(ValueError): qa.transform(D, FIXTURES[D]*2)
        with self.assertRaises(ValueError): qa.transform(D, qa.transform(D, FIXTURES[D]))


if __name__ == '__main__': unittest.main()
