import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from verify_online_merge import verify, MergeGateError


class MergeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)
        self.git('init','-q','-b','main')
        self.git('config','user.email','qa@example.invalid')
        self.git('config','user.name','QA')
        self.write('shared','first\nsecond\nthird\n')
        self.write('delete_me','base')
        self.base=self.save('base')

    def tearDown(self):
        self.tmp.cleanup()

    def git(self,*args):
        return subprocess.check_output(['git','-C',str(self.repo),*args],stderr=subprocess.STDOUT).decode().strip()

    def write(self,name,value):
        path=self.repo/name
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_bytes(value if isinstance(value,bytes) else value.encode())

    def save(self,message):
        self.git('add','-A')
        self.git('commit','-qm',message)
        return self.git('rev-parse','HEAD')

    def candidate(self):
        self.git('switch','-qc','candidate',self.base)

    def test_disjoint_preserves_binary_deletion_mode_and_worktree(self):
        self.write('main_asset',b'\x00\xff')
        (self.repo/'delete_me').unlink()
        main=self.save('main')
        self.candidate()
        self.write('candidate_script','hello')
        os.chmod(self.repo/'candidate_script',0o755)
        self.write('odd\nname','safe')
        candidate=self.save('candidate')
        self.write('untracked','unchanged')
        before=self.git('status','--porcelain')
        report=verify(self.repo,main,candidate)
        self.assertTrue(report['passed'],report)
        self.assertEqual(report['main_paths'],2)
        self.assertEqual(report['candidate_paths'],2)
        self.assertEqual(report['unexpected_paths'],[])
        self.assertEqual(self.git('rev-parse','HEAD'),candidate)
        self.assertEqual(self.git('status','--porcelain'),before)
        self.assertEqual(self.git('rev-parse','main'),main)
        self.assertEqual(self.git('rev-parse','candidate'),candidate)

    def test_text_conflict(self):
        self.write('shared','main edit\n')
        main=self.save('main')
        self.candidate()
        self.write('shared','candidate edit\n')
        candidate=self.save('candidate')
        report=verify(self.repo,main,candidate)
        self.assertTrue(report['conflicts'])
        self.assertFalse(report['passed'])
        self.assertEqual(report['overlap'],['shared'])

    def test_file_directory_conflict_despite_no_exact_path_overlap(self):
        self.write('new','main file')
        main=self.save('main')
        self.candidate()
        self.write('new/nested','candidate file')
        candidate=self.save('candidate')
        report=verify(self.repo,main,candidate)
        self.assertEqual(report['overlap'],[])
        self.assertTrue(report['conflicts'])
        self.assertFalse(report['passed'])

    def test_identical_overlapping_edits_still_require_review(self):
        self.write('shared','same change')
        main=self.save('main')
        self.candidate()
        self.write('shared','same change')
        candidate=self.save('candidate')
        report=verify(self.repo,main,candidate)
        self.assertFalse(report['conflicts'])
        self.assertFalse(report['passed'])
        self.assertEqual(report['overlap'],['shared'])

    def test_reject_moving_ref_or_abbreviated_sha(self):
        for bad in ('main',self.base[:8],'0'*40,'--help'):
            with self.assertRaises(MergeGateError):
                verify(self.repo,bad,self.base)

    def test_rename_preserves_disjoint_changes(self):
        self.git('mv','delete_me','renamed')
        main=self.save('rename')
        self.candidate()
        self.write('candidate','other')
        candidate=self.save('candidate')
        report=verify(self.repo,main,candidate)
        self.assertTrue(report['passed'],report)
        self.assertEqual(report['main_paths'],2)


if __name__=='__main__': unittest.main(verbosity=2)
