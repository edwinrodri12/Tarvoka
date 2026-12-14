import io
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
import audit_api36_profile_delivery as a


class ProfileTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory();self.addCleanup(tmp.cleanup);root=Path(tmp.name)
        self.aab=root/'test.aab';self.apk=root/'test.apk'
        self.meta={a.PREFIX+n:magic+b'1234payload' for n,magic in a.MAGIC.items()}
        self.old={'installTime/assets/project.binary':b'game'}|self.meta
        self.new={'assets/project.binary':b'game'}|{a.TARGET+n:self.meta[a.PREFIX+n] for n in a.MAGIC}

    def write(self,path,rows):
        with zipfile.ZipFile(path,'w') as z:
            for n,v in rows.items():z.writestr(n,v)

    def compare(self):
        self.write(self.aab,self.old);self.write(self.apk,self.new)
        return a.compare_release_assets(self.aab,self.apk)

    def test_exact_profile_pair(self):
        row=self.compare();self.assertEqual((row['asset_entries'],row['generated_profile_entries']),(1,2))

    def test_missing_changed_extra_refused(self):
        original=dict(self.new)
        for modified in ({k:v for k,v in original.items() if not k.endswith('profm')},original|{'assets/dexopt/baseline.prof':b'pro\0modified'},original|{'assets/dexopt/unexpected':b'x'},original|{'assets/project.binary':b'modified'}):
            self.new=modified
            with self.assertRaisesRegex(ValueError,'Asset/profile parity differs'):self.compare()

    def test_incomplete_or_invalid_metadata(self):
        original=dict(self.old)
        for modified in ({k:v for k,v in original.items() if not k.endswith('profm')},original|{a.PREFIX+'other.prof':b'x'},original|{a.PREFIX+'baseline.prof':b'bad magic'}):
            self.old=modified
            with self.assertRaises(ValueError):self.compare()

    def test_game_asset_collision(self):
        self.old['base/assets/dexopt/baseline.prof']=b'other'
        with self.assertRaisesRegex(ValueError,'collides'):self.compare()

    def test_absent_profiles_not_an_exception(self):
        self.old={'installTime/assets/project.binary':b'game'};self.new={'assets/project.binary':b'game'}
        self.assertEqual(self.compare()['generated_profile_entries'],0)
        self.new['assets/dexopt/baseline.prof']=b'pro\0extra'
        with self.assertRaisesRegex(ValueError,'extra='):self.compare()


@unittest.skipUnless(os.environ.get('TARVOKA_RELEASE_AAB_ARCHIVE'),'Explicit actual release artifacts not supplied')
class ActualReleaseTests(unittest.TestCase):
    def test_actual_release_and_universal_profile_relocation(self):
        aab_archive=Path(os.environ['TARVOKA_RELEASE_AAB_ARCHIVE']);apk_archive=Path(os.environ['TARVOKA_RELEASE_UNIVERSAL_ARCHIVE'])
        for p,pin in ((aab_archive,'b41f632213fd801ea54fe022dddbfe025a5f0b92f52d6df1c6baefdaadecdc70'),(apk_archive,'32f9e4f737ffe933b3292382d290c898e8ce2ded3e2ba4976fb296ebc2563d3b')):
            self.assertEqual(a.hashlib.sha256(p.read_bytes()).hexdigest(),pin)
        with tempfile.TemporaryDirectory() as tmp,zipfile.ZipFile(aab_archive) as z,zipfile.ZipFile(apk_archive) as q:
            root=Path(tmp);aab=root/'release.aab';apk=root/'universal.apk';aab.write_bytes(z.read('TARVOKA-api36-release-qa.aab'));apk.write_bytes(q.read('universal.apk'))
            row=a.compare_release_assets(aab,apk);self.assertEqual((row['asset_entries'],row['generated_profile_entries']),(1302,2))
            self.assertEqual(row['generated_profile_sha256'],{'assets/dexopt/baseline.prof':'23364d3fc6058d1efc47ed5d0c7beb8ef6888b934ed9bf08db7ad9ebe5603e25','assets/dexopt/baseline.profm':'0f7516aa17335446c4e7a6898664c4018b4720cb40a425cd3a94d3915c2be711'})


if __name__=='__main__':unittest.main()
