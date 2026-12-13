"""Synthetic binding/projection tests; strict-auditor fixture is not gameplay proof."""
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from zipfile import ZipFile, ZipInfo

import audit_android_current_egl as qa


def encode(value):
    return json.dumps(value).encode()


def pack(files):
    buf = io.BytesIO()
    with ZipFile(buf, 'w') as z:
        for name, raw in files.items():
            z.writestr(name, raw)
    return buf.getvalue()


# Deliberately synthetic auditor only exercises the handoff protocol.
MOCK = '''import hashlib, json, pathlib, sys
checkout, apk, active = sys.argv[1:4]
a, r = pathlib.Path(apk), pathlib.Path(active)
assert sys.argv[4:] == ['--network-mode', 'normal', '--require-terminal']
sha = hashlib.sha256((a/'TARVOKA-playable-emulator-qa.apk').read_bytes()).hexdigest()
assert (a/'apk.sha256').read_text() == (r/'apk.sha256').read_text() == sha+'  TARVOKA-playable-emulator-qa.apk\\n'
ref = hashlib.sha256((r/'battle-reference.json').read_bytes()).hexdigest()
receipt = json.loads((r/'android/active-battle-receipt.json').read_text())
assert receipt['schema']==6 and receipt['apk_sha256']==sha
assert (r/'android/focus-final.json').read_text()=='fixture-focus'
print(json.dumps(dict(status='PASS', checkout=checkout, apk_sha256=sha, reference_sha256=ref, network={'mode':'normal'})))
'''


class CurrentEglTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def source(self, script=MOCK):
        root = self.root/'source'; root.mkdir()
        p = root/qa.AUDITOR; p.parent.mkdir(parents=True); p.write_text(script)
        subprocess.run(['git','init','-q',str(root)],check=True)
        def git(*args):
            return subprocess.check_output(['git','-C',str(root),*args],text=True).strip()
        git('add','.'); git('-c','user.name=QA','-c','user.email=qa@example.invalid','commit','-qm','fixture')
        return root,git('rev-parse','HEAD'),(qa.sha(p.read_bytes())+'  '+qa.AUDITOR+'\n').encode()

    def fixture(self, checkout='a'*40, manifest=b'fixture', *, original_changes=None, variant_changes=None):
        entries = {name:b'fixture' for name in qa.SIGNATURES | {qa.DEX,'classes.dex','classes3.dex','classes4.dex',
                  'AndroidManifest.xml','assets/project.binary','lib/x86_64/libgodot_android.so'}}
        if original_changes:
            entries.update(original_changes)
        apks = {'original':pack(entries), 'control':pack(dict(entries,**{qa.DEX:b'control'})),
                'patched':pack(dict(entries,**{qa.DEX:b'patched',**(variant_changes or {})}))}
        hashes = {k:qa.sha(v) for k,v in apks.items()}
        ref = b'{"schema":1}'
        common = {'source_commit.txt':(checkout+'\n').encode(),'main-source.sha256':manifest,
                  'apk.sha256':(hashes['original']+'  '+qa.APK+'\n').encode(),'battle-reference.json':ref,
                  'battle-reference.sha256':(qa.sha(ref)+'  battle-reference.json\n').encode()}
        base = dict(status='PASS',historical_sha256=hashes['original'],target_dex=qa.DEX,unchanged_other_dex=3)
        matched = dict(common,**{'control.apk':apks['control'],'patched.apk':apks['patched'],
                       'apks.sha256':(''.join(hashes[k]+'  '+k+'.apk\n' for k in ('control','patched'))).encode(),
                       'variant-comparison.json':encode(dict(base,control_sha256=hashes['control'],patched_sha256=hashes['patched'])),
                       'class-splice.json':encode(dict(base,historical_target_sha256=qa.sha(entries[qa.DEX]),
                         control_target_sha256=qa.sha(b'control'),patched_target_sha256=qa.sha(b'patched')))})
        runtime = dict(common,**{k:matched[k] for k in qa.MATCHED})
        runtime.update({'variant.txt':b'control\n','exit-code.txt':b'0\n','android/focus-final.json':b'fixture-focus',
                        'android/active-battle-receipt.json':encode(dict(schema=6,status='PASS',physical_phone=False,apk_sha256=hashes['control']))})
        return dict(common,**{qa.APK:apks['original']}),matched,runtime

    def project(self, files, checkout='a'*40, variant='control'):
        target = self.root/'projection'; target.mkdir()
        with ZipFile(io.BytesIO(pack(files[0]))) as a, ZipFile(io.BytesIO(pack(files[1]))) as b, ZipFile(io.BytesIO(pack(files[2]))) as c:
            report = qa.prepare(a,b,c,target,checkout,variant)
        return target,report

    def test_projection_preserves_original_and_runtime_bytes(self):
        files = self.fixture(); target,r = self.project(files)
        self.assertEqual((target/'apk'/qa.APK).read_bytes(),files[1]['control.apk'])
        self.assertEqual((target/'active/android/focus-final.json').read_bytes(),files[2]['android/focus-final.json'])
        self.assertEqual((target/'active/apk.sha256').read_text(),r['variant_sha256']+'  '+qa.APK+'\n')
        self.assertNotEqual((target/'active/apk.sha256').read_bytes(),files[2]['apk.sha256'])
        self.assertEqual(r['original_apk_sha256'],qa.sha(files[0][qa.APK]))

    def test_original_to_variant_mutation(self):
        files=self.fixture(variant_changes={'assets/project.binary':b'changed'})
        with self.assertRaisesRegex(ValueError,'Unexpected original-to-variant'):
            self.project(files)

    def test_receipt_mismatch(self):
        files=self.fixture(); files[2]['main-source.sha256']=b'altered'
        with self.assertRaisesRegex(ValueError,'Original receipt mismatch'):
            self.project(files)

    def test_wrong_variant_or_failed_trial(self):
        files=self.fixture();files[2]['exit-code.txt']=b'1'
        with self.assertRaisesRegex(ValueError,'Wrong variant or failed trial'):
            self.project(files)

    def test_legacy_schema_refused(self):
        files=self.fixture(); key='android/active-battle-receipt.json';r=json.loads(files[2][key]);r['schema']=3;files[2][key]=encode(r)
        with self.assertRaisesRegex(ValueError,'Invalid current runtime'):
            self.project(files)

    def test_nonobject_receipts_refused(self):
        files=self.fixture(); files[2]['android/active-battle-receipt.json']=b'[]'
        with self.assertRaisesRegex(ValueError,'Invalid current runtime'):
            self.project(files)

    def test_nested_runtime_path_refused(self):
        files=self.fixture(); files[2]['android/subdir/extra']=b'bad'
        with self.assertRaisesRegex(ValueError,'Unexpected runtime archive path'):
            self.project(files)

    def test_outer_sha_and_unsafe_members(self):
        path=self.root/'a.zip';path.write_bytes(pack({'safe':b'x'}))
        with self.assertRaisesRegex(ValueError,'SHA-256 mismatch'),qa.verified_zip(path,'0'*64):pass
        for name in ('../escape','/absolute','a//b','a/../b','.'):
            path.write_bytes(pack({name:b'x'}))
            with self.subTest(name=name),self.assertRaisesRegex(ValueError,'Unsafe ZIP member'),qa.verified_zip(path,qa.sha(path.read_bytes())):pass
        with ZipFile(path,'w') as z:
            entry=ZipInfo('link');entry.create_system=3;entry.external_attr=0o120777<<16;z.writestr(entry,'target')
        with self.assertRaisesRegex(ValueError,'Unsafe ZIP member'),qa.verified_zip(path,qa.sha(path.read_bytes())):pass

    def test_duplicate_json(self):
        with self.assertRaisesRegex(ValueError,'Duplicate JSON key'):qa.strict_json(b'{"schema":6,"schema":3}')

    def execute(self, script=MOCK):
        root,checkout,manifest=self.source(script); files=self.fixture(checkout,manifest)
        paths=[self.root/(str(i)+'.zip') for i in range(3)]
        for path,values in zip(paths,files):path.write_bytes(pack(values))
        hashes=[qa.sha(p.read_bytes()) for p in paths]
        result=qa.audit(*paths,hashes,checkout,'control',root,'normal')
        self.assertEqual(hashes,[qa.sha(p.read_bytes()) for p in paths])
        return result

    def test_strict_subprocess_handoff(self):
        self.assertEqual(self.execute()['strict_audit']['status'],'PASS')

    def test_strict_nonpass_not_promoted(self):
        with self.assertRaisesRegex(ValueError,'Strict auditor output identity mismatch'):
            self.execute(MOCK.replace("status='PASS'","status='FAIL'"))

    def test_strict_command_failure_not_promoted(self):
        with self.assertRaises(subprocess.CalledProcessError):self.execute(MOCK+'\nraise SystemExit(7)\n')

    def test_dirty_or_wrong_checkout(self):
        root,checkout,manifest=self.source()
        with self.assertRaisesRegex(ValueError,'Wrong or dirty source checkout'):qa.verify_source(root,'0'*40,manifest)
        (root/qa.AUDITOR).write_text('modified')
        with self.assertRaisesRegex(ValueError,'Wrong or dirty source checkout'):qa.verify_source(root,checkout,manifest)

    def test_manifest_hash_mismatch(self):
        root,checkout,manifest=self.source()
        with self.assertRaisesRegex(ValueError,'Source hash mismatch'):
            qa.verify_source(root,checkout,('0'*64+'  '+qa.AUDITOR+'\n').encode())


if __name__ == '__main__':
    unittest.main()
