import json
from pathlib import Path
import subprocess
import tempfile
import unittest
import android_3d_metrics as m


def mem(pid='11', pss=140000, rss=240000):
    return (f'** MEMINFO in pid {pid} [{m.PKG}] **\n App Summary\n TOTAL PSS: {pss} TOTAL RSS: {rss} TOTAL SWAP PSS: 0\n').encode()


class Metrics(unittest.TestCase):
    def test_parse(self):
        self.assertEqual(m.parse_meminfo(mem(), '11'), dict(pss_kib=140000, rss_kib=240000, swap_pss_kib=0))
        self.assertIsNone(m.parse_meminfo(mem().replace(b'TOTAL RSS: 240000 ', b''), '11')['rss_kib'])
        self.assertEqual(m.parse_launch(b'Status: ok\nTotalTime: 45\nWaitTime: 51\nThisTime: -1\n'), dict(ThisTime_ms=None, TotalTime_ms=45, WaitTime_ms=51))
        self.assertIsNone(m.parse_launch(b'Status: ok\n')['TotalTime_ms'])

    def test_parse_rejections(self):
        variants = [mem('12'), mem().replace(m.PKG.encode(), b'other'), mem()+mem(), mem().replace(b'140000', b'0'), mem().replace(b'140000', b'-1'), mem().replace(b'240000', b'100000'), mem().replace(b'TOTAL PSS:', b'TOTAL:'), mem()+b'TOTAL PSS: 10', mem().replace(b'140000', b'NaN')]
        for raw in variants:
            with self.subTest(raw=raw), self.assertRaises(ValueError): m.parse_meminfo(raw, '11')
        for raw in (b'Status: timeout', b'Status: ok\nTotalTime: 1\nTotalTime: 2', b'Status: ok\nWaitTime: -2', b'Status: ok\nTotalTime: nan'):
            with self.subTest(raw=raw), self.assertRaises(ValueError): m.parse_launch(raw)

    def test_sample_replay_and_corruption(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); pid=['11']; tick=iter(range(1000)); clock=lambda:next(tick)
            probe=m.Probe(root, lambda *args,**kw:mem(pid[0]), lambda:pid[0], clock)
            probe.sample('home','11',10); pid[0]='22';probe.sample('cold','22',20)
            (root/'initial-launch.txt').write_text('Status: ok\nTotalTime: 56\n')
            expected=[('home','11'),('cold','22')]
            report=m.replay(root,expected,['initial'])
            self.assertEqual((report['sampled'],report['sampled_peak_pss_kib']),(2,140000))
            self.assertFalse(report['gpu_frame_time_measured']);self.assertFalse(report['production_approved'])
            with self.assertRaises(ValueError):m.replay(root,expected[::-1],['initial'])
            path=root/'metrics/home.meminfo.txt';path.write_bytes(mem(pss=140001))
            with self.assertRaises(ValueError):m.replay(root,expected,['initial'])
            path.write_bytes(mem());p=root/'metrics/samples.json';old=p.read_bytes();r=json.loads(old);r['samples'][0]['memory']['pss_kib']=1;p.write_text(json.dumps(r))
            with self.assertRaises(ValueError):m.replay(root,expected,['initial'])
            p.write_bytes(old);(root/'metrics/extra').touch()
            with self.assertRaises(ValueError):m.replay(root,expected,['initial'])

    def test_unavailable_never_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            def timeout(*args,**kwargs):raise subprocess.TimeoutExpired('adb',12)
            p=m.Probe(tmp,timeout,lambda:'11');p.sample('home','11',10)
            r=m.replay(tmp,[('home','11')],[])
            self.assertEqual(r['unavailable'],1);self.assertIsNone(r['sampled_peak_pss_kib'])
        with tempfile.TemporaryDirectory() as tmp:
            ids=iter(['11','22']);p=m.Probe(tmp,lambda *a,**kw:mem(),lambda:next(ids));p.sample('home','11',10)
            self.assertEqual(m.replay(tmp,[('home','11')],[])['unavailable'],1)

    def test_bound_receipt_and_required_scope(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            self.assertIsNone(m.replay_receipt(root,{},[],required=False))
            with self.assertRaises(ValueError):m.replay_receipt(root,{},[],required=True)
            probe=m.Probe(root,lambda *a,**kw:mem(),lambda:'11');probe.sample('home','11',10)
            for stage in ('initial','resume','cold'):(root/(stage+'-launch.txt')).write_text('Status: ok\n')
            receipt={'metrics_sha256':m.sha((root/'metrics/samples.json').read_bytes())}
            self.assertEqual(m.replay_receipt(root,receipt,[('home','11')],required=True)['sampled'],1)
            with self.assertRaises(ValueError):m.replay_receipt(root,{},[('home','11')],required=False)
            with self.assertRaises(ValueError):m.replay_receipt(root,{'metrics_sha256':'0'*64},[('home','11')],required=True)

    def test_bad_sample_identity(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=m.Probe(tmp,lambda *a,**kw:mem(),lambda:'11')
            for name,duration in (('../bad',0),('home',-1),('home',True)):
                with self.assertRaises(ValueError):p.sample(name,'11',duration)
            p.sample('home','11',0)
            with self.assertRaises(ValueError):p.sample('home','11',0)


if __name__=='__main__':unittest.main()
