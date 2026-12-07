"""Deterministic archive retrieval tests; no network or credentials required."""
import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest

from download_m03_archive import ArchiveError, download


class ArchiveDownloadContract(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.target = Path(self.tmp.name) / 'archive.zip'
        self.payload = b'known archive bytes'
        self.expected = hashlib.sha256(self.payload).hexdigest()
        self.calls = []
        self.pauses = []

    def run_download(self, outcomes, *, repo='owner/repo', artifact='123', expected=None):
        outcomes = iter(outcomes)
        def runner(command, *, stdout, timeout, check):
            self.assertEqual(command, ['gh', 'api', '--method', 'GET', f'repos/{repo}/actions/artifacts/{artifact}/zip'])
            self.assertEqual(timeout, 90)
            self.assertFalse(check)
            self.calls.append(command)
            status, data = next(outcomes)
            stdout.write(data)
            if status == 'timeout':
                raise subprocess.TimeoutExpired(command, timeout)
            return subprocess.CompletedProcess(command, status)
        try:
            download(repo, artifact, self.expected if expected is None else expected,
                     self.target, runner=runner, pause=self.pauses.append)
        finally:
            self.assertEqual(list(self.target.parent.glob('*.part')), [])

    def test_retry_partial_and_timeout(self):
        self.run_download([(1,b'partial'),('timeout',b'partial2'),(0,self.payload)])
        self.assertEqual(self.target.read_bytes(), self.payload)
        self.assertEqual(len(self.calls),3)
        self.assertEqual(self.pauses,[5,10])

    def test_exhausted_preserves_existing_target(self):
        self.target.write_bytes(b'previous')
        with self.assertRaisesRegex(ArchiveError,'four attempts'):
            self.run_download([(1,b'partial')]*4)
        self.assertEqual(self.target.read_bytes(),b'previous')
        self.assertEqual(len(self.calls),4)
        self.assertEqual(self.pauses,[5,10,15])

    def test_wrong_hash_is_terminal(self):
        with self.assertRaisesRegex(ArchiveError,'SHA256 mismatch'):
            self.run_download([(0,b'corrupt')])
        self.assertFalse(self.target.exists())
        self.assertEqual(len(self.calls),1)
        self.assertEqual(self.pauses,[])

    def test_invalid_identity_before_network(self):
        for args in ({'repo':'owner/repo/extra'}, {'artifact':'-1'}, {'expected':'bad'}):
            with self.subTest(args=args), self.assertRaises(ArchiveError):
                self.run_download([],**args)
        self.assertEqual(self.calls,[])

    def test_success_replaces_existing_target(self):
        self.target.write_bytes(b'previous')
        self.run_download([(0,self.payload)])
        self.assertEqual(self.target.read_bytes(),self.payload)
        self.assertEqual(self.pauses,[])


if __name__ == '__main__':
    unittest.main()
