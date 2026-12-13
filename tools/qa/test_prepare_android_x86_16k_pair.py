import struct
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch
import prepare_android_x86_16k_pair as qa


def elf(alignment, machine=62):
    raw=bytearray(256);raw[:7]=b'\x7fELF\x02\x01\x01'
    struct.pack_into('<HHIQQQIHHHHHH',raw,16,3,machine,1,0,64,0,0,64,56,1,0,0,0)
    struct.pack_into('<IIQQQQQQ',raw,64,1,4,0,0,0,len(raw),len(raw),alignment)
    return bytes(raw)


class X86PairTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.a=self.root/'old.apk';self.b=self.root/'control.apk';self.c=self.root/'new.apk'
        self.old={n:elf(4096) for n in qa.LIBS};self.old['assets/game']=b'game';self.old['classes.dex']=b'dex'
        self.new=dict(self.old,**{n:elf(16384) for n in qa.LIBS});self.pins={n:qa.sha(self.new[n]) for n in qa.LIBS}
        self.write(self.a,dict(self.old,**{n:b'signature' for n in qa.SIGNATURES}));self.write(self.b,self.old);self.write(self.c,self.new)
        p=patch.object(qa,'ORIGINAL',qa.digest(self.a));p.start();self.addCleanup(p.stop)

    def write(self,path,rows,compression=zipfile.ZIP_STORED):
        with zipfile.ZipFile(path,'w',compression=compression) as z:
            for n,v in rows.items():z.writestr(n,v)

    def verify(self):return qa.verify(self.a,self.b,self.c,self.pins)

    def test_exact_pair(self):
        row=self.verify();self.assertEqual(row['unchanged_payload_entries'],2)
        self.assertEqual(row['variants']['backport']['native'][next(iter(qa.LIBS))]['elf_alignments'],[16384])

    def test_elf_invalid_arch_alignment_and_bounds(self):
        for data in (elf(16384,183),elf(1),elf(12288),elf(16384)[:100]):
            with self.assertRaises(ValueError):qa.elf_alignments(data)
        data=bytearray(elf(16384));struct.pack_into('<Q',data,64+32,999999)
        with self.assertRaises(ValueError):qa.elf_alignments(data)

    def test_changed_payload_pin_and_signature(self):
        for rows in (dict(self.new,**{'classes.dex':b'changed'}),dict(self.new,**{'assets/game':b'changed'}),dict(self.new,**{'META-INF/OTHER.RSA':b'unknown'})):
            self.write(self.c,rows)
            with self.assertRaises(ValueError):self.verify()
        self.write(self.c,self.new);self.pins[next(iter(qa.LIBS))]='0'*64
        with self.assertRaises(ValueError):self.verify()

    def test_duplicate_paths_missing_abi_and_compression(self):
        for rows in (dict(self.new,**{'assets/../escape':b'x'}),dict(self.new,**{'lib/arm64-v8a/extra.so':b'x'})):
            self.write(self.c,rows)
            with self.assertRaises(ValueError):self.verify()
        self.write(self.c,self.new,zipfile.ZIP_DEFLATED)
        with self.assertRaisesRegex(ValueError,'compressed'):self.verify()
        self.write(self.c,self.new)
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.c,'a') as z:z.writestr('classes.dex',b'dex')
        with self.assertRaisesRegex(ValueError,'Invalid archive'):self.verify()

    def test_prepare_pair(self):
        native=self.root/'native';native.mkdir()
        for n in qa.NAMES:(native/n).write_bytes(elf(16384))
        def contract(path):
            needed=['libc.so']
            if path.parent==native and path.name=='libc++_shared.so':needed.append('libm.so')
            return dict(soname=[path.name],jni=['Java_foo'] if path.name=='libgodot_android.so' else [],needed=needed)
        with patch.object(qa,'elf_contract',side_effect=contract):
            self.assertEqual(qa.prepare(self.a,native,self.root/'pair')['status'],'PASS')
            (native/qa.NAMES[0]).write_bytes(elf(4096))
            with self.assertRaisesRegex(ValueError,'Candidate not 16 KiB'):qa.prepare(self.a,native,self.root/'rejected')
        self.assertFalse((self.root/'rejected').exists())


if __name__=='__main__':unittest.main()
