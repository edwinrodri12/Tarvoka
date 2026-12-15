"""Host fixtures for the narrow Godot 4.3 cross-ABI comparison."""
import ctypes
import io
import struct
import unittest
import zipfile

import audit_android_cross_abi as qa


def gdc(word=b'abcd', tail=b'tokens', version=100):
    return b'GDSC'+struct.pack('<II',version,0)+b'\0'*12+word+b'\0'*4+tail


def cache(uid, path=b'res://texture.png'):
    return struct.pack('<IQI',1,uid,len(path))+path


def archive(uid=123, word=b'abcd', tail=b'tokens', scene=b'abcde', image=b'image',
            import_uid=None, extra=None):
    stream=io.BytesIO()
    entries={qa.UID_CACHE:cache(uid),'assets/game.gdc':gdc(word,tail),
             'assets/texture.png.import':b'[remap]\nuid="'+(import_uid or qa.uid_text(uid)).encode()+b'"\n',
             'assets/texture.ctex':image,'assets/main.scn':b'RSRCtestPackedScene_'+scene+b'\0end'}
    entries.update(extra or {})
    with zipfile.ZipFile(stream,'w') as z:
        for n,v in entries.items(): z.writestr(n,v)
    return zipfile.ZipFile(stream)


class CrossAbiTests(unittest.TestCase):
    def test_gdc_ignores_only_unused_header_word(self):
        self.assertEqual(qa.gdc_payload(gdc()),qa.gdc_payload(gdc(b'1234')))
        self.assertNotEqual(qa.gdc_payload(gdc()),qa.gdc_payload(gdc(tail=b'tokenz')))
        raw=gdc();changed=raw[:12]+b'\1'+raw[13:]
        self.assertNotEqual(qa.gdc_payload(raw),qa.gdc_payload(changed))

    def test_gdc_rejects_unsupported_or_truncated(self):
        for raw in (b'',gdc(version=101),gdc()[:20],b'GDSC'+struct.pack('<II',100,qa.MAX_SCRIPT+1)):
            with self.subTest(raw=raw), self.assertRaises(ValueError): qa.gdc_payload(raw)

    def test_zstd_single_frame_exact_length(self):
        raw=gdc(); payload=raw[12:]; lib=qa.zstd()
        lib.ZSTD_compress.argtypes=[ctypes.c_void_p,ctypes.c_size_t,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_int]
        lib.ZSTD_compress.restype=ctypes.c_size_t
        buf=ctypes.create_string_buffer(1024); size=lib.ZSTD_compress(buf,len(buf),payload,len(payload),1)
        packed=raw[:8]+struct.pack('<I',len(payload))+buf.raw[:size]
        self.assertEqual(qa.gdc_payload(packed),qa.gdc_payload(raw))
        for invalid in (packed+b'x',packed[:-1],packed[:8]+struct.pack('<I',len(payload)+1)+packed[12:]):
            with self.assertRaises(ValueError): qa.gdc_payload(invalid)

    def test_uid_encoding_and_cache(self):
        self.assertEqual(qa.uid_text(34),'uid://ba')
        self.assertEqual(qa.uid_text(25),'uid://0')
        self.assertEqual(qa.uid_cache(cache(123)),{'res://texture.png':qa.uid_text(123)})
        for raw in (cache(123)+b'x',cache(123)[:-1],cache(0),cache(123,b'res://../x'),struct.pack('<I',2)+cache(123)[4:]*2):
            with self.assertRaises(ValueError): qa.uid_cache(raw)

    def test_known_diff_classes(self):
        with archive() as a, archive(uid=456,word=b'1234',scene=b'54321') as b:
            row=qa.assets(a,b)
        self.assertEqual(row['counts'],dict(exact=1,tokenizer_equal=1,import_uid_only=1,uid_cache=1,scene_id_only=1))

    def test_unexpected_change_fails(self):
        for kw,error in ((dict(tail=b'changed'),'tokenizer payload differs'),(dict(image=b'changed'),'Unclassified'),
                         (dict(import_uid='uid://b'),'UID cache/import'),(dict(extra={'assets/other':b'x'}),'Asset inventory')):
            with self.subTest(kw=kw),archive() as a,archive(**kw) as b,self.assertRaisesRegex(ValueError,error):qa.assets(a,b)

    def test_native_machine_mismatch(self):
        stream=io.BytesIO(); hdr=bytearray(64);hdr[:7]=b'\x7fELF\x02\x01\x01';struct.pack_into('<HH',hdr,16,3,62)
        with zipfile.ZipFile(stream,'w') as z:z.writestr('lib/arm64-v8a/libgodot_android.so',hdr)
        with zipfile.ZipFile(stream) as z,self.assertRaisesRegex(ValueError,'ELF identity'):qa.native_inventory(z,'arm64-v8a',183)


if __name__=='__main__':unittest.main()
