"""Host-only class splice contract fixtures."""
import io
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path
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
