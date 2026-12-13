import concurrent.futures
import os
from pathlib import Path
import sys
import tempfile
import threading
import time
import unittest

from persistent_engine import PersistentEngine

PEER = '''import json,os,pathlib,sys,time
root=pathlib.Path(sys.argv[1])
assert root.stat().st_mode & 0o077 == 0
(root/'ready.tmp').write_bytes(b'v1'); os.replace(root/'ready.tmp',root/'ready')
count=0
while True:
    request=root/'request.json'
    if not request.exists():
        time.sleep(.002); continue
    data=json.loads(request.read_text()); payload=data['payload']; count+=1
    mode=payload['snapshot']
    if mode=='exit': sys.exit(3)
    if mode=='timeout': time.sleep(5)
    if mode=='slow': time.sleep(.3)
    result={'job':data['job'],'result':{'pid':os.getpid(),'count':count,'payload':payload}}
    if mode=='wrong': result['job']='different'
    request.unlink()
    temp=root/'reply.tmp'; temp.write_text(json.dumps(result)); os.replace(temp,root/'reply.json')
'''


class PoolTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.peer = Path(self.folder.name) / 'peer.py'
        self.peer.write_text(PEER)

    def pool(self, **kwargs):
        pool = PersistentEngine([sys.executable, str(self.peer)], **kwargs)
        self.addCleanup(pool.close)
        return pool

    def test_reuses_process_and_separates_payloads(self):
        pool = self.pool(size=1)
        first = pool.apply('one', 0, 0, '{}')
        second = pool.view('two', 1, 9)
        self.assertEqual(first['pid'], second['pid'])
        self.assertEqual(second['count'], 2)
        self.assertEqual(second['payload'], {'snapshot':'two','seat':1,'revision':9,'op':'view'})

    def test_parallel_workers_bounded(self):
        pool = self.pool(size=2)
        barrier = threading.Barrier(2)
        def call(i):
            barrier.wait(2)
            return pool.apply('slow', i, 0, '{}')
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
            result = list(executor.map(call, range(2)))
        self.assertEqual(len({r['pid'] for r in result}), 2)
        self.assertEqual({r['payload']['seat'] for r in result}, {0,1})

    def test_saturation(self):
        pool = self.pool(size=1, acquire_timeout=.02)
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as executor:
            job = executor.submit(pool.apply, 'slow', 0, 0, '{}')
            deadline = time.monotonic()+2
            while not pool.available.empty() and time.monotonic()<deadline:
                time.sleep(.005)
            self.assertTrue(pool.available.empty())
            with self.assertRaisesRegex(TimeoutError, 'pool busy'):
                pool.view('other', 1, 0)
            job.result(3)
        self.assertEqual(pool.view('next', 0, 0)['count'], 2)

    def test_recycles_crashed_process(self):
        pool = self.pool(size=1)
        old = pool.view('ok', 0, 0)['pid']
        with self.assertRaisesRegex(RuntimeError, 'worker exited'):
            pool.view('exit', 0, 0)
        new = pool.view('ok', 1, 0)
        self.assertNotEqual(old, new['pid'])
        self.assertEqual(new['count'], 1)

    def test_recycles_timeout(self):
        pool = self.pool(size=1, timeout=.15)
        with self.assertRaises(TimeoutError):
            pool.view('timeout', 0, 0)
        self.assertIsNone(pool.workers[0].folder)
        self.assertEqual(pool.view('ok', 0, 0)['count'], 1)

    def test_rejects_wrong_receipt(self):
        pool = self.pool(size=1)
        with self.assertRaisesRegex(RuntimeError, 'invalid worker receipt'):
            pool.view('wrong', 0, 0)
        self.assertEqual(pool.view('ok', 0, 0)['count'], 1)

    def test_close_terminates_and_cleans(self):
        pool = self.pool(size=1)
        pool.view('ok', 0, 0)
        process, path = pool.workers[0].process, pool.workers[0].folder.name
        pool.close()
        self.assertIsNotNone(process.poll())
        self.assertFalse(os.path.exists(path))
        with self.assertRaisesRegex(RuntimeError, 'pool closed'):
            pool.view('ok', 0, 0)

    def test_startup_failure(self):
        self.peer.write_text('raise SystemExit(2)')
        pool = self.pool(size=1, startup_timeout=3)
        with self.assertRaises((RuntimeError, TimeoutError)):
            pool.view('ok', 0, 0)
        self.assertIsNone(pool.workers[0].folder)

    def test_retirement_after_max_jobs(self):
        pool = self.pool(size=1, max_jobs=2)
        first = pool.view('one', 0, 0)
        second = pool.view('two', 1, 1)
        self.assertEqual(first['pid'], second['pid'])
        self.assertIsNone(pool.workers[0].process)
        third = pool.view('three', 0, 2)
        self.assertNotEqual(third['pid'], first['pid'])
        self.assertEqual(third['count'], 1)

    def test_bounded_admission(self):
        pool = self.pool(size=1, max_waiters=0)
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as executor:
            job = executor.submit(pool.view, 'slow', 0, 0)
            deadline = time.monotonic()+2
            while not pool.available.empty() and time.monotonic()<deadline:
                time.sleep(.005)
            self.assertTrue(pool.available.empty())
            with self.assertRaisesRegex(TimeoutError, 'pool admission full'):
                pool.view('other', 1, 0)
            job.result(3)
        self.assertEqual(pool.view('next', 0, 0)['count'], 2)

    def test_input_limit(self):
        pool = self.pool(size=1)
        with self.assertRaisesRegex(ValueError, 'oversized'):
            pool.view('x'*6291456, 0, 0)
        self.assertIsNone(pool.workers[0].process)

if __name__ == '__main__': unittest.main(verbosity=2)
