"""Restricted single-DEX ART profile parser tests."""
import struct
import unittest
import zlib
import audit_api36_back_profile_symbols as a


def body(raw,meta=False):
    z=zlib.compress(raw)
    header=(b"prm\x00002\x00"+struct.pack("<H",1) if meta else b"pro\x00010\x00"+b"\x01")
    return header+struct.pack("<II",len(raw),len(z))+z


def profile(crc=123,cache=0,bitmap=b"\x11",classdelta=1):
    # 3 methods: hot 0, startup 0, post-startup 1; class type index 1.
    raw=struct.pack("<HHIII",11,1,4,crc,3)+b"classes.dex"
    return body(raw+struct.pack("<HHH",0,cache,classdelta)+bitmap)


class Tests(unittest.TestCase):
    def test_flags(self):
        self.assertEqual(a.parse_profile(profile(),123,3,3),({0:3,1:4},[1]))
    def test_wrong_dex_identity(self):
        for crc,methods in ((124,3),(123,4)):
            with self.assertRaisesRegex(ValueError,"checksum/count/key mismatch"):
                a.parse_profile(profile(),crc,methods,3)
    def test_invalid_region_and_padding(self):
        for raw in (profile(cache=1),profile(bitmap=b"\x91"),profile(classdelta=3),profile()+b"x",profile()[:-1]):
            with self.assertRaises(ValueError):a.parse_profile(raw,123,3,3)
    def test_metadata(self):
        raw=struct.pack("<HH",0,11)+b"classes.dex"+struct.pack("<IHH",3,1,1)
        self.assertEqual(a.parse_metadata(body(raw,True),3,3),[1])
        for bad in (raw+b"x",raw[:-1],raw[:15]+struct.pack("<IHH",4,1,1)):
            with self.assertRaises(ValueError):a.parse_metadata(body(bad,True),3,3)
    def test_delta_duplicate(self):
        with self.assertRaises(ValueError):a.delta_list(a.Reader(b"\x01\x00\x00\x00"),2,3)
    def test_trailing_zlib_stream(self):
        raw=b"test";c=zlib.compress(raw)+zlib.compress(b"x")
        x=b"pro\x00010\x00\x01"+struct.pack("<II",len(raw),len(c))+c
        with self.assertRaises(ValueError):a.decode(x,b"pro\x00010\x00")
    def test_dex_reject_bad_header(self):
        with self.assertRaises(ValueError):a.dex_tables(b"dex\n035\0"+bytes(104))


if __name__=="__main__":unittest.main(verbosity=2)
