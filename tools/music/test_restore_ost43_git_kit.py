import hashlib, subprocess, tempfile, unittest, zipfile
from pathlib import Path
from restore_ost43_git_kit import restore

class GitKitTest(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.root=Path(self.tmp.name)
        origin=self.root/'origin'; origin.mkdir()
        def git(path,*args):
            return subprocess.check_output(['git','-C',str(path),*args]).strip()
        git(origin,'init','-q'); git(origin,'config','user.name','QA'); git(origin,'config','user.email','qa@example.invalid')
        (origin/'a.txt').write_text('base\n'); git(origin,'add','a.txt'); git(origin,'commit','-qm','base')
        (origin/'a.txt').write_text('exact\n'); git(origin,'commit','-qam','candidate')
        shallow=self.root/'shallow_repo'; subprocess.run(['git','clone','-q','--depth=1',origin.as_uri(),str(shallow)],check=True)
        self.commit=git(shallow,'rev-parse','HEAD').decode(); self.tree=git(shallow,'rev-parse','HEAD^{tree}').decode()
        self.parts={'commit.txt':(self.commit+'\n').encode(),'tree.txt':(self.tree+'\n').encode(),'shallow':(self.commit+'\n').encode(),'checkout.pack':subprocess.check_output(['git','-C',str(shallow),'pack-objects','--stdout','--revs'],input=(self.commit+'\n').encode())}
        self.parts['SHA256SUMS']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in self.parts.items()).encode()
        self.kit=self.root/'kit.zip'; self.write(self.parts)
    def tearDown(self): self.tmp.cleanup()
    def write(self,parts):
        with zipfile.ZipFile(self.kit,'w') as z:
            for k,v in parts.items(): z.writestr(k,v)
    def test_restore(self):
        dest=self.root/'dest'; restore(self.kit,dest,self.commit,self.tree)
        self.assertEqual((dest/'a.txt').read_text(),'exact\n'); self.assertFalse((dest/'.git/config').read_text().find('http.extraheader')>=0)
        with self.assertRaisesRegex(ValueError,'no overwrite'): restore(self.kit,dest,self.commit,self.tree)
    def test_tampered(self):
        self.parts['checkout.pack']+=b'bad'; self.write(self.parts)
        with self.assertRaisesRegex(ValueError,'Checksum mismatch'): restore(self.kit,self.root/'dest',self.commit,self.tree)
        self.assertFalse((self.root/'dest').exists())
    def test_wrong_commit(self):
        with self.assertRaisesRegex(ValueError,'commit mismatch'): restore(self.kit,self.root/'dest','0'*40,self.tree)
    def test_extra_path(self):
        self.parts['../evil']=b'bad'; self.write(self.parts)
        with self.assertRaisesRegex(ValueError,'Unexpected'): restore(self.kit,self.root/'dest',self.commit,self.tree)
        self.assertFalse((self.root/'evil').exists())

if __name__=='__main__': unittest.main()
