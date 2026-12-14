"""Host fixtures for exact export comparison, including nonmasked-byte changes."""
import ctypes as C
import io
import struct
import unittest
from zipfile import ZipFile
import audit_api36_godot_export_equivalence as a


class Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lib=a.decoder()
        cls.lib.ZSTD_compressBound.argtypes=[C.c_size_t]
        cls.lib.ZSTD_compressBound.restype=C.c_size_t
        cls.lib.ZSTD_compress.argtypes=[C.c_void_p,C.c_size_t,C.c_void_p,C.c_size_t,C.c_int]
        cls.lib.ZSTD_compress.restype=C.c_size_t

    def compressed(self,raw):
        cap=self.lib.ZSTD_compressBound(len(raw))
        buf=C.create_string_buffer(cap)
        n=self.lib.ZSTD_compress(buf,cap,raw,len(raw),3)
        self.assertFalse(self.lib.ZSTD_isError(n))
        return b"GDSC"+struct.pack("<II",100,len(raw))+buf.raw[:n]

    def test_gdc_padding_only(self):
        raw=struct.pack("<IIIII",1,2,3,0,4)+b"payload"
        other=raw[:12]+b"\xff\x00\x03\x01"+raw[16:]
        x,y=self.compressed(raw),self.compressed(other)
        self.assertEqual(a.gdc(x,self.lib),a.gdc(y,self.lib))
        self.assertNotEqual(a.gdc(x,self.lib),a.gdc(self.compressed(other+b"x"),self.lib))

    def test_gdc_preserves_header_fields(self):
        raw=struct.pack("<IIIII",1,2,3,0,4)+b"payload"
        x=self.compressed(raw)
        for offset in (0,4,8,16,20):
            other=bytearray(raw);other[offset]^=1
            self.assertNotEqual(a.gdc(x,self.lib),a.gdc(self.compressed(bytes(other)),self.lib))

    def test_gdc_reject_bad_frame(self):
        x=self.compressed(b"\0"*20)
        for bad in (x+b"x",x[:-1],x[:4]+struct.pack("<I",101)+x[8:],
                    x[:8]+struct.pack("<I",a.CAP+1)+x[12:]):
            with self.assertRaises(ValueError):
                a.gdc(bad,self.lib)

    def packed(self,ident=b"abc12"):
        x=b"local://PackedScene_"+ident+b"\0"
        return a.SCENE_MAGIC+struct.pack("<I",12)+b"PackedScene\0"+struct.pack("<I",len(x))+x+b"payloadRSRC"

    def test_scene_preserves_data(self):
        x=self.packed()
        self.assertEqual(a.scene(x),a.scene(self.packed(b"def34")))
        self.assertNotEqual(a.scene(x),a.scene(x.replace(b"payload",b"Payload")))
        for bad in (x.replace(b"local://",b"other://"),x+x,x.replace(b"PackedScene\0",b"WrongScene\0",1)):
            with self.assertRaises(ValueError):a.scene(bad)

    def cache(self,duplicate=False):
        paths=[f"res://assets/fixture{i}.png".encode() for i in range(26)]
        return struct.pack("<I",26)+b"".join(struct.pack("<QI",1 if duplicate else i+1,len(p))+p for i,p in enumerate(paths))

    def test_uid_cache_bounds_and_uniqueness(self):
        good=self.cache()
        self.assertEqual(len(a.uid_cache(good)),26)
        for bad in (good+b"x",good[:-1],self.cache(True),good.replace(b"fixture0.png",b"../xture.png",1)):
            with self.assertRaises(ValueError):a.uid_cache(bad)

    def test_uid_canonical_base(self):
        self.assertEqual(a.uid_number("b"),1)
        self.assertEqual(a.uid_number("0"),25)
        self.assertEqual(a.uid_number("8"),33)
        self.assertEqual(a.uid_number("ba"),34)
        for t in ("a","ab","z","9","A","b"*20):
            with self.assertRaises(ValueError):a.uid_number(t)

    def test_import_uid_cache_cross_check(self):
        buffer=io.BytesIO()
        paths=[]
        with ZipFile(buffer,"w") as z:
            z.writestr(a.UID_CACHE,self.cache())
            for i in range(26):
                path=a.GAME+f"assets/fixture{i}.png.import"; paths.append(path)
                uid=chr(98+i) if i<24 else str(i-24)
                # 25 -> '0', 26 -> '1'.
                z.writestr(path,f'[remap]\nuid="uid://{uid}"\n')
        with ZipFile(buffer) as z:
            self.assertEqual(len(a.verify_imports(z,paths)[0]),26)
            with self.assertRaises(ValueError):a.verify_imports(z,paths[:-1])
        buffer=io.BytesIO()
        with ZipFile(buffer,"w") as z:
            z.writestr(a.UID_CACHE,self.cache())
            z.writestr(paths[0],'[remap]\nuid="uid://c"\n')
        with ZipFile(buffer) as z:
            with self.assertRaisesRegex(ValueError,"Import UID/cache mismatch"):a.verify_imports(z,paths[:1])


if __name__=="__main__":unittest.main(verbosity=2)
