import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import audit_android_native_loader as qa


def fixture():
    raw = bytearray(0x10000)
    raw[:7] = b'\x7fELF\x02\x01\x01'
    ph = [(1,4,0,0,0,0x4000,0x4000,0x4000),
          (1,5,0x4000,0x4000,0,0x4000,0x4000,0x4000),
          (1,6,0x8000,0x8000,0,0x4000,0x4000,0x4000),
          (1,6,0xc000,0xc000,0,0x4000,0x4000,0x4000),
          (0x6474e551,6,0,0,0,0,0,0),
          (0x6474e552,4,0x8000,0x8000,0,0x4000,0x4000,1),
          (4,4,0x400,0x400,0,152,152,4),
          (2,6,0x8000,0x8000,0,256,256,8)]
    struct.pack_into('<HHIQQQIHHHHHH',raw,16,3,183,1,0,64,0,0,64,56,len(ph),0,0,0)
    for i,p in enumerate(ph):
        struct.pack_into('<IIQQQQQQ',raw,64+i*56,*p)
    struct.pack_into('<III',raw,0x400,8,132,1)
    raw[0x40c:0x414] = b'Android\0'
    struct.pack_into('<I',raw,0x414,21)
    raw[0x418:0x41d] = b'r28b\0'
    struct.pack_into('<II',raw,0x600,1,2)
    tags = [(30,8),(0x6ffffffb,1),(9,24),(11,24),(20,7),(4,0x600),(6,0x700),(5,0x800),(10,32),
            (7,0x900),(8,48),(23,0x980),(2,24),(0x6ffffff9,1),(0,0)]
    for i,t in enumerate(tags):
        struct.pack_into('<QQ',raw,0x8000+i*16,*t)
    struct.pack_into('<QQq',raw,0x900,0x8100,1027,0)
    struct.pack_into('<QQq',raw,0x918,0xc100,(1<<32)|257,0)
    struct.pack_into('<QQq',raw,0x980,0xc108,(1<<32)|1026,0)
    return raw


class LoaderTests(unittest.TestCase):
    def test_valid(self):
        row=qa.inspect(fixture())
        self.assertEqual(row['total_relocations'],3)
        self.assertEqual(row['android_note']['api'],21)
        self.assertEqual(row['dynamic_symbols'],2)

    def test_header_and_load_permissions(self):
        for off,fmt,value in [(18,'<H',62),(64+56+4,'<I',7),(64+56+48,'<Q',4096),(64+56+16,'<Q',0),(64+4*56+4,'<I',7),(64+5*56+40,'<Q',0x2000)]:
            with self.subTest(off=off):
                data=fixture();struct.pack_into(fmt,data,off,value)
                with self.assertRaises(ValueError):qa.inspect(data)

    def test_note_and_dynamic_metadata(self):
        for off,fmt,value in [(0x414,'<I',24),(0x400,'<I',0xfffffff0),(0x8000,'<Q',22),(0x8008,'<Q',0),(0x8000+4*16+8,'<Q',17),(0x600+4,'<I',0)]:
            with self.subTest(off=off):
                data=fixture();struct.pack_into(fmt,data,off,value)
                with self.assertRaises(ValueError):qa.inspect(data)

    def test_relocations_reject_invalid_targets_and_types(self):
        for off,value in [(0x900,0x4000),(0x900,0x8101),(0x918,0x8100),(0x920,(2<<32)|257),(0x908,999),(0x908,(1<<32)|1027),(0x908,(1<<32)|257),(0x988,(1<<32)|1025)]:
            with self.subTest(off=off,value=value):
                data=fixture();struct.pack_into('<Q',data,off,value)
                with self.assertRaises(ValueError):qa.inspect(data)

    def test_table_bounds_and_relative_prefix(self):
        for i,value in [(9,0xfffffff0),(10,47),(11,0x900),(13,2)]:
            with self.subTest(tag=i):
                data=fixture();struct.pack_into('<Q',data,0x8000+i*16+8,value)
                with self.assertRaises(ValueError):qa.inspect(data)

    def test_inventory_and_pins(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);data=fixture()
            with patch.object(qa,'PINS',{'lib.so':qa.hashlib.sha256(data).hexdigest()}):
                with self.assertRaises(ValueError):qa.audit(root)
                (root/'lib.so').write_bytes(data)
                self.assertEqual(qa.audit(root)['status'],'PASS')
                (root/'lib.so').write_bytes(data+b'x')
                with self.assertRaisesRegex(ValueError,'pin mismatch'):qa.audit(root)


if __name__=='__main__':unittest.main()
