import tempfile
from pathlib import Path
import unittest
import zipfile

from audit_android_studio_delta import REMOVED, RETAINED, compare, resources


class StudioDeltaTests(unittest.TestCase):
    def setUp(self):
        self.after={n:"original" for n in RETAINED|{"assets/scenes/Main.tscn.remap"}}
        self.before={**self.after,**{n:"studio" for n in REMOVED}}

    def test_exact_delta(self):
        result=compare(self.before,self.after)
        self.assertEqual(len(result["removed"]),12)
        self.assertFalse(result["runtime_certified"])
        self.assertEqual(result["identical_bytes"],len(self.after))

    def test_regenerated_resource_reported_not_hidden(self):
        self.after["assets/scenes/Main.tscn.remap"]="regenerated"
        result=compare(self.before,self.after)
        self.assertEqual(result["changed_paths"],["assets/scenes/Main.tscn.remap"])

    def test_extra_or_missing_unrelated_path_denied(self):
        for after in ({**self.after,"assets/extra": "x"},
                      {n:v for n,v in self.after.items() if not n.endswith("Main.tscn.remap")},
                      {**self.after,next(iter(REMOVED)):"studio"}):
            with self.subTest(after=after),self.assertRaises(ValueError):
                compare(self.before,after)

    def test_retained_helper_must_exist_in_both(self):
        for n in RETAINED:
            self.before.pop(n);self.after.pop(n)
        with self.assertRaisesRegex(ValueError,"terrain helper"):
            compare(self.before,self.after)

    def test_unsafe_archive_denied(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"sample.zip"
            with zipfile.ZipFile(p,"w") as z:
                z.writestr("assets/../foreign",b"x")
            with self.assertRaisesRegex(ValueError,"Unsafe archive"):
                resources(p,"assets/")


if __name__=="__main__":
    unittest.main(verbosity=2)
