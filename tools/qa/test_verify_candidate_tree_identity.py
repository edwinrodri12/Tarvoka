import subprocess
import tempfile
import unittest
from pathlib import Path

from verify_candidate_tree_identity import audit, commit_tree


class Identity(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git('init', '-q')
        self.git('config', 'user.name', 'QA')
        self.git('config', 'user.email', 'qa@example.invalid')
        (self.root/'Main.gd').write_text('original\n')
        self.first = self.commit('first')

    def git(self, *args):
        return subprocess.check_output(['git','-C',str(self.root),*args]).decode().strip()

    def commit(self, msg):
        self.git('add','-A')
        self.git('commit','-q','--allow-empty','-m',msg)
        return self.git('rev-parse','HEAD')

    def test_identical_tree_not_certified(self):
        second = self.commit('empty')
        r = audit(self.root,self.first,second)
        self.assertEqual(r['status'],'IDENTICAL_TREE_ONLY')
        self.assertEqual(r['changed_paths'],[])
        self.assertFalse(any(r[k] for k in r if k.endswith('_approved')))

    def test_game_and_harness_change_fail_closed(self):
        (self.root/'Main.gd').write_text('changed\n')
        (self.root/'qa.txt').write_text('harness\n')
        second = self.commit('change')
        r = audit(self.root,self.first,second)
        self.assertEqual(r['status'],'REVALIDATION_REQUIRED')
        self.assertEqual(r['changed_paths'],['Main.gd','qa.txt'])
        self.assertEqual(r['changed_path_count'],2)

    def test_deletion_and_newline_path(self):
        (self.root/'Main.gd').unlink()
        (self.root/'new\npath').write_text('x')
        second = self.commit('replace')
        self.assertEqual(audit(self.root,self.first,second)['changed_paths'],['Main.gd','new\npath'])

    def test_reject_mutable_or_noncommit_refs(self):
        for ref in ('HEAD', self.first[:7], self.git('rev-parse','HEAD^{tree}')):
            with self.subTest(ref=ref), self.assertRaises(ValueError):
                commit_tree(self.root,ref)

    def test_cli_exit_codes(self):
        script = Path(__file__).with_name('verify_candidate_tree_identity.py')
        def run(target):
            return subprocess.run(['python3',str(script),'--repo',str(self.root),
                '--evidence-commit',self.first,'--target-commit',target],capture_output=True).returncode
        self.assertEqual(run(self.first),0)
        (self.root/'Main.gd').write_text('modified')
        self.assertEqual(run(self.commit('different')),1)
        self.assertEqual(run('HEAD'),2)


if __name__ == '__main__':
    unittest.main()
