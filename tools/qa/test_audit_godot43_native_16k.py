import tempfile
import unittest
from pathlib import Path
from test_audit_android_16k_pages import elf
import audit_godot43_native_16k as qa


class PairTests(unittest.TestCase):
    def test_both_libraries_required_and_checked(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / qa.NAMES[0]).write_bytes(elf())
            with self.assertRaises(ValueError): qa.audit(root)
            (root / qa.NAMES[1]).write_bytes(elf(4096))
            self.assertEqual(qa.audit(root)['status'], 'FAIL')
            (root / qa.NAMES[1]).write_bytes(elf())
            self.assertEqual(qa.audit(root)['status'], 'PASS')
            (root / 'unclassified.so').write_bytes(elf())
            with self.assertRaises(ValueError): qa.audit(root)

    def test_wrong_architecture(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for n in qa.NAMES: (root / n).write_bytes(elf(machine=62))
            with self.assertRaises(ValueError): qa.audit(root)


if __name__ == '__main__': unittest.main()
