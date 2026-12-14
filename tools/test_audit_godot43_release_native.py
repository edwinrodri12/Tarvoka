import copy
import unittest

from audit_godot43_release_native import DEBUG, parse_dynamic, parse_symbols, compare


class ReleaseNativeTests(unittest.TestCase):
    def setUp(self):
        self.debug={name:{"sha256":value,"soname":name,
                          "needed":["libc.so","libc++_shared.so"] if name.startswith("libgodot") else ["libc.so"],
                          "segments":[{"page_aligned":True}],
                          "jni":["Java_Example_"+str(i) for i in range(37)] if name.startswith("libgodot") else [],
                          "strong_imports":["memcmp@LIBC"]} for name,value in DEBUG.items()}
        self.release=copy.deepcopy(self.debug)
        self.release["libgodot_android.so"]["sha256"]="a"*64

    def test_valid_release_without_runtime_claim(self):
        r=compare(self.debug,self.release)
        self.assertEqual(r["debug_required_jni"],37)
        self.assertFalse(r["runtime_certified"])
        self.assertFalse(r["production_approved"])

    def test_symbol_parser(self):
        rows=""" 1: 0000000 12 FUNC GLOBAL DEFAULT 13 Java_Example_start
 2: 0000000 12 FUNC GLOBAL DEFAULT UND Java_Example_not_exported
 3: 0000000 12 FUNC GLOBAL DEFAULT UND memcmp@LIBC (2)
 4: 0000000 12 FUNC WEAK DEFAULT UND weakSymbol
 5: 0000000 12 FUNC GLOBAL HIDDEN 13 Java_Example_hidden
 6: 0000000 12 FUNC GLOBAL DEFAULT 13 JNI_OnLoad
"""
        got=parse_symbols(rows)
        self.assertEqual(got["jni"],["JNI_OnLoad","Java_Example_start"])
        self.assertEqual(got["strong_imports"],["Java_Example_not_exported","memcmp@LIBC"])

    def test_dynamic_parser(self):
        got=parse_dynamic("0x1 (NEEDED) Shared library: [libc.so]\n0xe (SONAME) Library soname: [libtest.so]")
        self.assertEqual(got,{"soname":"libtest.so","needed":["libc.so"]})
        with self.assertRaises(ValueError):
            parse_dynamic("0x1 (NEEDED) Shared library: [libc.so]")

    def test_debug_reuse_denied(self):
        with self.assertRaisesRegex(ValueError,"reused"):
            compare(self.debug,self.debug)

    def test_mutations_denied(self):
        for field,value in (("jni",[]),("soname","other.so"),("needed",["foreign.so"]),("segments",[{"page_aligned":False}])):
            with self.subTest(field=field):
                release=copy.deepcopy(self.release)
                release["libgodot_android.so"][field]=value
                with self.assertRaises(ValueError):
                    compare(self.debug,release)
        self.release["libc++_shared.so"]["sha256"]="b"*64
        with self.assertRaisesRegex(ValueError,"libc\\+\\+ changed"):
            compare(self.debug,self.release)


if __name__=="__main__":
    unittest.main(verbosity=2)
