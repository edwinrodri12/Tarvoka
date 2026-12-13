"""Synthetic ELF and ZIP layouts, not native device evidence."""
import io
import struct
import unittest
import zipfile

import audit_android_16k_pages as qa


def elf(align=16384,offset=0,address=0,filesz=64,memsz=128,machine=183,kind=1):
    raw=bytearray(128);raw[:7]=b'\x7fELF\x02\x01\x01'
    struct.pack_into('<HHIQQQIHHHHHH',raw,16,3,machine,1,0,64,0,0,64,56,1,0,0,0)
    struct.pack_into('<IIQQQQQQ',raw,64,kind,5,offset,address,0,filesz,memsz,align)
    return bytes(raw)


def apk(payload,stored=False,aligned=False):
    name='lib/arm64-v8a/libgodot_android.so';stream=io.BytesIO()
    with zipfile.ZipFile(stream,'w') as z:
        item=zipfile.ZipInfo(name);item.compress_type=zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
        if aligned:
            pad=qa.PAGE-30-len(name)-4
            item.extra=struct.pack('<HH',0xcafe,pad)+b'\0'*pad
        z.writestr(item,payload)
    return stream.getvalue()


class PageAlignmentTests(unittest.TestCase):
    def test_elf_16k_or_larger(self):
        for align in (16384,65536): self.assertTrue(qa.load_segments(elf(align),183)[0]['aligned'])

    def test_elf_rejects_4k_or_incongruent(self):
        for kwargs in (dict(align=4096),dict(align=24576),dict(address=4096)):
            self.assertFalse(qa.load_segments(elf(**kwargs),183)[0]['aligned'])

    def test_declared_alignment_must_be_fully_congruent(self):
        for align in (32768,65536,131072):
            self.assertFalse(qa.load_segments(elf(align,address=16384),183)[0]['aligned'])
            self.assertTrue(qa.load_segments(elf(align,address=align),183)[0]['aligned'])
        self.assertEqual(qa.audit(apk(elf(65536,address=16384),stored=True,aligned=True))['status'],'FAIL')

    def test_virtual_address_overflow(self):
        with self.assertRaisesRegex(ValueError,'PT_LOAD bounds'):
            qa.load_segments(elf(address=2**64-16384,memsz=32768),183)

    def test_invalid_elf(self):
        for raw in (elf()[:90],elf(filesz=129,memsz=130),elf(filesz=100,memsz=20),elf(machine=62),elf(kind=2)):
            with self.assertRaises(ValueError):qa.load_segments(raw,183)

    def test_compressed_does_not_mask_elf_failure(self):
        row=qa.audit(apk(elf(4096)))
        self.assertEqual(row['status'],'FAIL')
        self.assertIsNone(next(iter(row['libraries'].values()))['zip_aligned'])
        self.assertEqual(qa.audit(apk(elf()))['status'],'PASS')

    def test_stored_library_zip_alignment(self):
        self.assertEqual(qa.audit(apk(elf(),stored=True))['status'],'FAIL')
        self.assertEqual(qa.audit(apk(elf(),stored=True,aligned=True))['status'],'PASS')

    def test_missing_runtime(self):
        stream=io.BytesIO()
        with zipfile.ZipFile(stream,'w') as z:z.writestr('assets/game',b'fixture')
        with self.assertRaisesRegex(ValueError,'Missing ARM64'):qa.audit(stream.getvalue())


if __name__=='__main__':unittest.main()
