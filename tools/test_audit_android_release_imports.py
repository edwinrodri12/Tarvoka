import hashlib
from pathlib import Path
import tempfile
import unittest

from audit_android_release_imports import inspect, NDK_REVISION

ENGINE="libgodot_android.so"
CPP="libc++_shared.so"


class ReleaseImportTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.native=self.root/"native";self.native.mkdir()
        self.ndk=self.root/"ndk";self.ndk.mkdir()
        (self.ndk/"source.properties").write_text("Pkg.Revision = "+NDK_REVISION+"\n")
        self.pins={}
        for n in (ENGINE,CPP):
            p=self.native/n;p.write_bytes(n.encode());self.pins[n]=hashlib.sha256(p.read_bytes()).hexdigest()
        self.sysroot=self.ndk/"toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android"
        for level in (21,23):
            p=self.sysroot/str(level)/"libc.so";p.parent.mkdir(parents=True);p.write_bytes(b"stub")
        self.missing=False

    def read(self,path,*args):
        if args[0]=="-dW":
            return "0x1 (NEEDED) Shared library: [libc.so]\n"+("0x2 (NEEDED) Shared library: ["+CPP+"]\n" if path.name==ENGINE else "")
        if args[0]=="-VW":
            return "Version needs section '.gnu.version_r':\n  File: libc.so Cnt: 1\n  Name: LIBC Flags: none Version: 2\n"
        if path.name=="libc.so":
            name="other@@LIBC" if self.missing and path.parent.name=="23" else "memcmp@@LIBC"
            return "1: 0 0 FUNC GLOBAL DEFAULT 2 "+name+"\n"
        name="engine_export" if path.name==ENGINE else "cpp_export"
        rows="1: 0 0 FUNC GLOBAL DEFAULT 2 "+name+"\n2: 0 0 FUNC GLOBAL DEFAULT UND memcmp@LIBC (2)\n"
        if path.name==ENGINE:
            rows+="3: 0 0 FUNC GLOBAL DEFAULT UND cpp_export\n4: 0 0 FUNC WEAK DEFAULT UND optional\n"
        return rows

    def test_direct_providers_and_weak_imports(self):
        r=inspect(self.native,self.ndk,self.pins,self.read)
        self.assertTrue(r["all_strong_available"])
        self.assertFalse(r["runtime_certified"])
        self.assertEqual(r["libraries"][ENGINE]["levels"]["23"]["weak_count"],1)

    def test_missing_version_blocks_without_claim(self):
        self.missing=True
        r=inspect(self.native,self.ndk,self.pins,self.read)
        self.assertFalse(r["all_strong_available"])
        self.assertEqual(r["libraries"][ENGINE]["levels"]["23"]["missing_strong"],["memcmp@LIBC"])

    def test_wrong_ndk_or_library_denied(self):
        p=self.ndk/"source.properties";p.write_text("Pkg.Revision = 1\n")
        with self.assertRaisesRegex(ValueError,"NDK revision"):
            inspect(self.native,self.ndk,self.pins,self.read)
        p.write_text("Pkg.Revision = "+NDK_REVISION+"\n")
        (self.native/ENGINE).write_bytes(b"wrong")
        with self.assertRaisesRegex(ValueError,"Native input changed"):
            inspect(self.native,self.ndk,self.pins,self.read)


if __name__=="__main__":
    unittest.main(verbosity=2)
