import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import ensure_pinned_git_objects as e


def git(repo,*args):
    return subprocess.check_output(['git','-C',str(repo),*args],stderr=subprocess.PIPE,text=True).strip()


class PinnedGit(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        root=Path(self.tmp.name);self.remote=root/'remote';self.remote.mkdir()
        git(self.remote,'init','-b','main');git(self.remote,'config','user.email','qa@example.invalid');git(self.remote,'config','user.name','QA Fixture')
        (self.remote/'file').write_text('main');git(self.remote,'add','file');git(self.remote,'commit','-m','main')
        self.main=git(self.remote,'rev-parse','HEAD')
        git(self.remote,'switch','-c','legacy');(self.remote/'file').write_text('legacy');git(self.remote,'commit','-am','legacy')
        self.legacy=git(self.remote,'rev-parse','HEAD');git(self.remote,'switch','main')
        self.local=root/'local';self.url=self.remote.as_uri();git(root,'clone','--single-branch','--branch','main',self.url,str(self.local))
    def test_fetch_missing_exact_commit_no_ref_changes(self):
        refs=git(self.local,'show-ref');head=git(self.local,'rev-parse','HEAD')
        self.assertNotEqual(subprocess.run(['git','-C',str(self.local),'cat-file','-t',self.legacy],capture_output=True).returncode,0)
        self.assertEqual(e.ensure(self.local,[self.main,self.legacy],expected_origin=self.url),{self.main:'present',self.legacy:'fetched'})
        self.assertEqual(git(self.local,'show-ref'),refs);self.assertEqual(git(self.local,'rev-parse','HEAD'),head)
        self.assertEqual((self.local/'file').read_text(),'main');self.assertFalse(git(self.local,'status','--porcelain'))
        self.assertEqual(e.ensure(self.local,[self.legacy],expected_origin=self.url),{self.legacy:'present'})
        self.assertEqual(git(self.local,'config','--local','--get-regexp','remote.origin.*').splitlines()[0],'remote.origin.url '+self.url)
    def test_reject_invalid_ids_origin_and_type(self):
        for values in ([],['main'],['--help'],['A'*40],[self.main,self.main],['0'*40]*17):
            with self.subTest(values=values),self.assertRaises(ValueError):e.ensure(self.local,values,expected_origin=self.url)
        with self.assertRaises(ValueError):e.ensure(self.local,[self.main])
        blob=git(self.local,'rev-parse','HEAD:file')
        with self.assertRaises(ValueError):e.ensure(self.local,[blob],expected_origin=self.url)
        with self.assertRaises(subprocess.CalledProcessError):e.ensure(self.local,['1'*40],expected_origin=self.url)
    def test_reject_multiple_origins(self):
        git(self.local,'config','--add','remote.origin.url','https://example.invalid/other')
        with self.assertRaises(ValueError):e.ensure(self.local,[self.main],expected_origin=self.url)


if __name__=='__main__':unittest.main()
