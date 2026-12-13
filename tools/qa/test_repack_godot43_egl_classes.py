"""Host-only class splice contract fixtures."""
import io
import json
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import repack_godot43_egl_classes as gl


def dex(names):
    size=112+len(names)*40
    data=bytearray(size)
    data[:8]=b"dex\n035\0"
    def u(off,v):struct.pack_into("<I",data,off,v)
    n=len(names);so=112;to=so+n*4;co=to+n*4
    for off,v in ((36,112),(40,0x12345678),(56,n),(60,so),(64,n),(68,to),(96,n),(100,co)):u(off,v)
    for i,name in enumerate(names):
        raw=name.encode();u(so+4*i,len(data));u(to+4*i,i);u(co+32*i,i)
        data.extend(bytes([len(raw)])+raw+b"\0")
    u(32,len(data));return bytes(data)


class SpliceTests(unittest.TestCase):
    def test_group_and_duplicate_ownership(self):
        name=gl.PREFIX+"$GLThread;"
        raw=dex([name,"Lother/Thing;"])
        self.assertEqual(gl.gl_group(gl.class_descriptors(raw)),{name})
        with self.assertRaisesRegex(ValueError,"Duplicate class across DEX"):
            gl.class_inventory({"classes.dex":raw,"classes2.dex":raw})
        with self.assertRaisesRegex(ValueError,"duplicate class"):
            gl.class_descriptors(dex([name,name]))

    def test_bad_bounds(self):
        raw=bytearray(dex(["Lfoo;"]))
        struct.pack_into("<I",raw,100,99999)
        with self.assertRaisesRegex(ValueError,"tables"):gl.class_descriptors(raw)

    def test_abi_and_marker(self):
        cls=gl.PREFIX+"$GLThread;";name=gl.smali_path(cls)
        base=b".class public Lfoo;\n.super Ljava/lang/Object;\n.method public run()V\n.end method\n"
        patched=base+b".field private generation:J\n# TARVOKA_EGL_QA\n"
        self.assertEqual(gl.verify_group({name:base},{name:base},{name:patched},{cls}),{name})
        with self.assertRaisesRegex(ValueError,"ABI mismatch"):
            gl.verify_group({name:base},{name:base},{name:patched.replace(b"run()V",b"run()I")},{cls})
        with self.assertRaisesRegex(ValueError,"marker"):
            gl.verify_group({name:base},{name:base},{name:base+b"# no marker"},{cls})

    def test_roundtrip_preserves_exact_difference_and_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest=Path(tmp)/"diagnostics";name="org/example/GLUtils.smali"
            old=b"    const/4 v0, 0x0\n";new=b"    const/4 v0, 0x1\n"
            gl.verify_roundtrip({name:old},{name:old},dest)
            self.assertFalse(dest.exists())
            with self.assertRaisesRegex(ValueError,"Historical round-trip differs"):
                gl.verify_roundtrip({name:old},{name:new},dest)
            row=json.loads((dest/"report.json").read_text())
            self.assertEqual(row["status"],"FAIL")
            item=row["mismatches"][0]
            self.assertEqual(item["name"],name)
            self.assertEqual(item["before_sha256"],gl.sha(old))
            self.assertEqual(item["after_sha256"],gl.sha(new))
            self.assertEqual((dest/(item["stem"]+".before.smali")).read_bytes(),old)
            self.assertEqual((dest/(item["stem"]+".after.smali")).read_bytes(),new)
            delta=(dest/(item["stem"]+".diff")).read_bytes()
            self.assertIn(b"-    const/4 v0, 0x0",delta)
            self.assertIn(b"+    const/4 v0, 0x1",delta)
            self.assertEqual(item["diff_sha256"],gl.sha(delta))

    def test_roundtrip_class_inventory_still_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest=Path(tmp)/"diagnostics"
            with self.assertRaisesRegex(ValueError,"inventory changed"):
                gl.verify_roundtrip({"old.smali":b"old"},{"new.smali":b"new"},dest)
            row=json.loads((dest/"report.json").read_text())
            self.assertEqual(row["removed"],["old.smali"])
            self.assertEqual(row["added"],["new.smali"])
            self.assertEqual(row["mismatches"],[])

    def test_pinned_default_boolean_only(self):
        name=gl.KNOWN_DEFAULT["name"]
        before=b".class public Lfixture;\n"+gl.EXPLICIT_FALSE+b".method public run()V\n.end method\n"
        after=before.replace(gl.EXPLICIT_FALSE,gl.IMPLICIT_FALSE)
        self.assertFalse(gl.known_static_default(name,before,after))
        pin=dict(name=name,before_sha256=gl.sha(before),after_sha256=gl.sha(after))
        with patch.object(gl,"KNOWN_DEFAULT",pin):
            self.assertEqual(gl.verify_roundtrip({name:before},{name:after}),[pin])
            for altered in (after.replace(b"run()V",b"run()I"),after+b"# extra\n",
                            before.replace(b"false",b"true")):
                with self.subTest(altered=altered),self.assertRaisesRegex(ValueError,"round-trip differs"):
                    gl.verify_roundtrip({name:before},{name:altered})
            with self.assertRaisesRegex(ValueError,"round-trip differs"):
                gl.verify_roundtrip({"other.smali":before},{"other.smali":after})
            with self.assertRaisesRegex(ValueError,"round-trip differs"):
                gl.verify_roundtrip({name:after},{name:before})

    def test_known_default_cannot_hide_other_difference(self):
        name=gl.KNOWN_DEFAULT["name"];before=gl.EXPLICIT_FALSE;after=gl.IMPLICIT_FALSE
        pin=dict(name=name,before_sha256=gl.sha(before),after_sha256=gl.sha(after))
        with patch.object(gl,"KNOWN_DEFAULT",pin),tempfile.TemporaryDirectory() as tmp:
            out=Path(tmp)/"diagnostics"
            with self.assertRaisesRegex(ValueError,"round-trip differs"):
                gl.verify_roundtrip({name:before,"other":b"old"},{name:after,"other":b"new"},out)
            row=json.loads((out/"report.json").read_text())
            self.assertEqual(row["known_default_equivalences"],[pin])
            self.assertEqual([r["name"] for r in row["mismatches"]],["other"])

    def test_write_keeps_other_dex_and_original_native(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);original=root/"old.apk";out=root/"new.apk"
            entries={"classes.dex":b"other","classes2.dex":b"target",
                     "assets/game":b"game","lib/x86_64/libgodot_android.so":b"native",
                     "META-INF/CERT.RSA":b"old"}
            with zipfile.ZipFile(original,"w") as z:
                for n,v in entries.items():z.writestr(n,v)
            gl.write_apk(original,out,"classes2.dex",b"new")
            self.assertEqual(gl.inventory(out.read_bytes()),dict({n:v for n,v in entries.items() if n!="META-INF/CERT.RSA"},**{"classes2.dex":b"new"}))
            with self.assertRaisesRegex(ValueError,"existing"):gl.write_apk(original,out,"classes2.dex",b"new")


if __name__=="__main__":unittest.main()
