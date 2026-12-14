import tempfile
import hashlib
import os
import struct
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import prepare_godot43_api36_template as base
import prepare_godot43_api36_x86_release_template as qa


class ReleaseTemplateTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup)
        self.root=Path(temp.name);self.template=self.root/'official.zip';self.output=self.root/'prepared.zip'
        self.native=self.root/'native';self.native.mkdir()
        self.release=b'new release engine';self.libc=b'new libc';self.debug=b'debug AAR byte fixture'
        (self.native/qa.GODOT).write_bytes(self.release);(self.native/qa.LIBC).write_bytes(self.libc)
        self.pin=qa.digest(self.native/qa.GODOT)
        self.debug_pin='d'*64
        self.rows={n:('fixture '+n).encode() for n in base.SOURCE_PINS}
        self.rows['config.gradle']=('\n'.join(x for x,_ in base.REPLACEMENTS)+'\nminSdk             : 21\n').encode()
        self.rows[base.WRAPPER]=b'distributionUrl=https\\://services.gradle.org/distributions/gradle-8.2-bin.zip\n'
        aar=self.root/'original-release.aar'
        self.write(aar,{**{n:b'original native '+n.encode() for n in qa.LIBS},
                        'classes.jar':b'original Java classes','jni/arm64-v8a/libgodot_android.so':b'original ARM64'})
        self.rows.update({qa.RELEASE_AAR:aar.read_bytes(),qa.DEBUG_AAR:self.debug})
        self.write(self.template,self.rows)
        for module,name,value in (
            (base,'SOURCE_PINS',{n:base.git_blob(self.rows[n]) for n in base.SOURCE_PINS}),
            (qa,'OFFICIAL',qa.digest(self.template)),
            (qa,'NATIVE',{qa.GODOT:self.pin,qa.LIBC:qa.digest(self.native/qa.LIBC)}),
            (qa,'inspect',lambda raw:{'sha256':base.sha(raw),'page_size':16384}),
            (qa,'elf_contract',self.contract)):
            p=patch.object(module,name,value);p.start();self.addCleanup(p.stop)

    def write(self,path,rows):
        with zipfile.ZipFile(path,'w') as z:
            for name,raw in rows.items():z.writestr(name,raw)

    def contract(self,path):
        deps=['libc.so']
        if path.parent==self.native and path.name==qa.LIBC:deps.append('libm.so')
        return dict(soname=[path.name],needed=deps,jni=['Java_fixture'] if path.name==qa.GODOT else [])

    def prepare(self):return qa.prepare(self.template,self.native,self.output,self.pin)

    def test_exact_release_only_and_preserved_other_abi(self):
        row=self.prepare()
        self.assertEqual(set(row['template']['changed']),{'config.gradle',base.WRAPPER,qa.RELEASE_AAR})
        self.assertEqual(set(row['release_aar']['changed']),qa.LIBS)
        self.assertEqual(row['prepared_sha256'],qa.digest(self.output))
        with zipfile.ZipFile(self.output) as z:
            self.assertEqual(z.read(qa.DEBUG_AAR),self.debug)
            aar=self.root/'new.aar';aar.write_bytes(z.read(qa.RELEASE_AAR))
        with zipfile.ZipFile(aar) as z:
            self.assertEqual(z.read('classes.jar'),b'original Java classes')
            self.assertEqual(z.read('jni/arm64-v8a/libgodot_android.so'),b'original ARM64')
            self.assertEqual(z.read('jni/x86_64/'+qa.GODOT),self.release)

    def test_debug_and_libc_pins_refused(self):
        for pin in (self.debug_pin,qa.NATIVE[qa.LIBC],'bad',None):
            with self.assertRaisesRegex(ValueError,'independently verified'):qa.release_pins(pin)
        self.assertFalse(self.output.exists())

    def test_native_drift_and_loader_failure(self):
        (self.native/qa.GODOT).write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'native pin mismatch'):self.prepare()
        (self.native/qa.GODOT).write_bytes(self.release)
        with patch.object(qa,'inspect',return_value={'sha256':self.pin,'page_size':4096}):
            with self.assertRaisesRegex(ValueError,'loader evidence mismatch'):self.prepare()
        self.assertFalse(self.output.exists())

    def test_wrong_jni_fails_atomically(self):
        with patch.object(qa,'elf_contract',return_value={'soname':['wrong'],'jni':[],'needed':[]}):
            with self.assertRaisesRegex(ValueError,'JNI or SONAME'):self.prepare()
        self.assertFalse(self.output.exists())

    def test_wrong_template_and_existing_output(self):
        self.output.write_bytes(b'keep')
        with self.assertRaisesRegex(ValueError,'new ZIP'):self.prepare()
        self.assertEqual(self.output.read_bytes(),b'keep')
        self.output.unlink();self.template.write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'template SHA'):self.prepare()

    def test_extra_native_inventory_and_link_refused(self):
        extra=self.native/'extra.so';extra.write_bytes(b'x')
        with self.assertRaisesRegex(ValueError,'inventory'):self.prepare()
        extra.unlink();p=self.native/qa.GODOT;p.unlink()
        original=self.root/'release.so';original.write_bytes(self.release);p.symlink_to(original)
        with self.assertRaisesRegex(ValueError,'native pin mismatch'):self.prepare()
        self.assertFalse(self.output.exists())


@unittest.skipUnless(os.environ.get('TARVOKA_X86_NATIVE_ARCHIVE'),'Explicit real artifact not supplied')
class ActualNativeTests(unittest.TestCase):
    def test_exact_real_x86_elf_and_negative_cases(self):
        p=Path(os.environ['TARVOKA_X86_NATIVE_ARCHIVE'])
        self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(),'5de570dd9fd954c1dc2cdddbe8a5f1ae318b34a4f6b8647bb79075a57ddc574a')
        with zipfile.ZipFile(p) as z:
            self.assertIsNone(z.testzip())
            for n,pin in qa.NATIVE.items():
                raw=z.read(n);row=qa.inspect(raw)
                self.assertEqual(row['sha256'],pin)
                self.assertEqual(row['alignments'],[16384]*4)
                wrong=bytearray(raw);struct.pack_into('<H',wrong,18,183)
                with self.assertRaisesRegex(ValueError,'Wrong x86_64'):qa.inspect(wrong)
                off=struct.unpack_from('<Q',raw,32)[0]
                for i in range(struct.unpack_from('<H',raw,56)[0]):
                    if struct.unpack_from('<I',raw,off+i*56)[0]==1:
                        wrong=bytearray(raw);struct.pack_into('<Q',wrong,off+i*56+48,4096)
                        with self.assertRaisesRegex(ValueError,'PT_LOAD'):qa.inspect(wrong)
                        break


if __name__=='__main__':unittest.main()
