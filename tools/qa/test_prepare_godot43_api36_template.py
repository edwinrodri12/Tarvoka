import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch
import prepare_godot43_api36_template as qa


class TemplateTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.template=self.root/'official.zip';self.aar=self.root/'old.aar';self.out=self.root/'patched.zip'
        self.native=self.root/'native';self.native.mkdir()
        for name in qa.NATIVE:(self.native/name).write_bytes(('new:'+name).encode())
        self.native_pins={n:qa.digest(self.native/n) for n in qa.NATIVE}
        self.rows={name:('fixture '+name).encode() for name in qa.SOURCE_PINS}
        self.rows['config.gradle']=('\n'.join(old for old,_ in qa.REPLACEMENTS)+'\nminSdk             : 21\n').encode()
        self.rows[qa.WRAPPER]=b'distributionUrl=https\\://services.gradle.org/distributions/gradle-8.2-bin.zip\n'
        self.write(self.aar,dict({n:b'old' for n in qa.LIBS},**{'classes.jar':b'java','jni/x86_64/libgodot_android.so':b'other ABI'}))
        self.rows.update({qa.DEBUG_AAR:self.aar.read_bytes(),'libs/release/godot-lib.template_release.aar':b'untouched release'})
        self.write(self.template,self.rows)
        for attr,value in [('SOURCE_PINS',{n:qa.git_blob(self.rows[n]) for n in qa.SOURCE_PINS}),('NATIVE',self.native_pins),('loader_audit',lambda p:{'status':'PASS'}),('elf_contract',self.contract)]:
            p=patch.object(qa,attr,value);p.start();self.addCleanup(p.stop)

    def contract(self,path):
        needed=['libc.so']
        if path.parent==self.native and path.name=='libc++_shared.so':needed.append('libm.so')
        return dict(soname=[path.name],needed=needed,jni=['Java_fixture_'+str(i) for i in range(37)] if path.name=='libgodot_android.so' else [])

    def write(self,path,rows):
        with zipfile.ZipFile(path,'w',compression=zipfile.ZIP_DEFLATED) as z:
            for n,v in rows.items():z.writestr(n,v)

    def prepare(self):return qa.prepare(self.template,qa.digest(self.template),self.native,self.out)

    def test_exact_changes_and_preserved_release(self):
        row=self.prepare()
        self.assertEqual(set(row['template']['changed']),{'config.gradle',qa.WRAPPER,qa.DEBUG_AAR})
        self.assertEqual(set(row['debug_aar']['changed']),qa.LIBS)
        with zipfile.ZipFile(self.out) as z:
            self.assertEqual(z.read('libs/release/godot-lib.template_release.aar'),b'untouched release')
            self.assertIn(b'minSdk             : 21',z.read('config.gradle'))
            self.assertIn(qa.GRADLE_SHA.encode(),z.read(qa.WRAPPER))
        self.assertEqual(row['prepared_sha256'],qa.digest(self.out))

    def test_wrong_pin_and_existing_destination(self):
        with self.assertRaisesRegex(ValueError,'SHA-256 mismatch'):qa.prepare(self.template,'0'*64,self.native,self.out)
        self.out.write_bytes(b'keep')
        with self.assertRaisesRegex(ValueError,'new ZIP'):self.prepare()
        self.assertEqual(self.out.read_bytes(),b'keep')

    def test_source_drift_no_partial_output(self):
        self.write(self.template,dict(self.rows,**{'config.gradle':b'changed'}))
        with self.assertRaisesRegex(ValueError,'source differs'):self.prepare()
        self.assertFalse(self.out.exists())

    def test_native_drift_and_jni_mismatch(self):
        (self.native/next(iter(qa.NATIVE))).write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Native pin changed'):self.prepare()
        self.assertFalse(self.out.exists())
        with patch.object(qa,'elf_contract',return_value={'soname':['wrong'],'jni':[],'needed':[]}):
            with self.assertRaisesRegex(ValueError,'JNI or SONAME'):self.prepare()

    def test_unsafe_and_duplicate_archive(self):
        self.write(self.template,dict(self.rows,**{'../escape':b'x'}))
        with self.assertRaisesRegex(ValueError,'Unsafe'):self.prepare()
        self.write(self.template,self.rows)
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.template,'a') as z:z.writestr('config.gradle',b'changed')
        with self.assertRaisesRegex(ValueError,'inventory'):self.prepare()


if __name__=='__main__':unittest.main()
