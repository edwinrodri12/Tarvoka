"""Synthetic raw-capture fixtures. Not native engine evidence."""
import json
import math
import unittest
from array import array
from pathlib import Path
from tempfile import TemporaryDirectory

import audit_sfx_loop_mix_ab as a
import audit_sfx_loop_channels as channels


class CaptureTest(unittest.TestCase):
    def test_numeric_metrics(self):
        values=array('f',[1.,-1.,.5,-.5,0.,0.])
        row=a.stats(values,0,3)
        self.assertEqual(row['mean'],0.)
        self.assertAlmostEqual(row['ac_rms'],math.sqrt(2.5/6))
        self.assertEqual(row['peak'],1.)
        self.assertEqual(row['max_delta'],.5)
        for start,count in [(-1,1),(0,0),(1,3),(True,1)]:
            with self.assertRaises(ValueError):
                a.stats(values,start,count)
        with self.assertRaises(ValueError):
            a.stats(array('f',[float('nan'),0.]),0,1)

    def fixture(self,root,mode,cue):
        rate=22050
        start=rate//4
        steady=2*(rate if cue=='mixed' else a.FRAMES[cue])
        stop=start+steady
        tail=a.rounded(.12*rate)
        count=stop+rate//2
        bias=.02 if mode=='v32' else 0.
        values=array('f')
        # Exact alternating AC, DC bias only in the old model. Include a
        # finite onset, stop and quiet tail; never claim these are Godot data.
        for i in range(count):
            v=(.05 if i%2==0 else -.05)+bias if i<stop else 0.
            values.extend((v,v))
        filename=f'{mode}_{cue}.f32le'
        (root/filename).write_bytes(values.tobytes())
        row={'mode':mode,'name':cue,'file':filename,'rate':rate,'frames':count,'steady_start':start,'steady_count':steady,'stop_frame':stop,'tail_count':tail}
        for key,interval in {'whole':(0,count),'start':(0,start),'steady':(start,steady),'stop':(stop,count-stop),'tail':(count-tail,tail)}.items():
            row[key]=a.stats(values,*interval)
        return row

    def test_complete_synthetic_inventory(self):
        with TemporaryDirectory() as tmp:
            root=Path(tmp)
            rows=[self.fixture(root,mode,cue) for cue in a.CUES+['mixed'] for mode in ('v32','v33')]
            report={'schema':1,'scope':a.SCOPE,'failures':0,'windows':rows}
            p=root/'ab.json';p.write_text(json.dumps(report))
            result=a.native(root)
            self.assertEqual(len(result['windows']),22)
            self.assertFalse(result['source_provenance_verified'])
            self.assertFalse(result['release_approved'])
            for wrong in [dict(report,failures=1),dict(report,schema=True),dict(report,windows=rows[:-1]),dict(report,windows=rows[::-1])]:
                p.write_text(json.dumps(wrong))
                with self.assertRaises(ValueError):a.native(root)
            p.write_text(json.dumps(report))
            with self.assertRaisesRegex(ValueError, 'stereo proof required'):
                a.native(root, require_channel_proof=True)
            # Synthetic samples remain synthetic; use the exact recorded PCM
            # identity fixture only to exercise the strict admission logic.
            reference = Path(__file__).resolve().parents[1]/'qa/sfx-mechanical-loop-centering.json'
            pinned = channels.reference_rows(reference.read_bytes())
            for row in rows:
                names = channels.CUES + channels.EXTRA if row['name']=='mixed' else (row['name'],)
                key = 'before_pcm_sha256' if row['mode']=='v32' else 'candidate_pcm_sha256'
                row['inputs'] = {cue: {'bytes':2*pinned[cue]['frames'], 'pcm_sha256':pinned[cue][key]} if cue in pinned else {'bytes':20,'pcm_sha256':'c'*64} for cue in names}
            strict = dict(report, schema=2)
            p.write_text(json.dumps(strict))
            proof = a.native(root, require_channel_proof=True)
            self.assertEqual(proof['channel_proof']['single_pairs'],10)
            self.assertFalse(proof['channel_proof']['native_origin_independently_verified'])
            self.assertFalse(proof['release_approved'])
            saved = rows[0]['inputs']
            rows[0]['inputs'] = {}
            p.write_text(json.dumps(strict))
            with self.assertRaisesRegex(ValueError, 'input inventory'):
                a.native(root, require_channel_proof=True)
            rows[0]['inputs'] = saved
            p.write_text(json.dumps(strict))
            (root/'extra.f32le').write_bytes(b'')
            with self.assertRaises(ValueError):a.native(root, require_channel_proof=True)

    def test_window_corruption(self):
        with TemporaryDirectory() as tmp:
            root=Path(tmp);row=self.fixture(root,'v32','boat_light')
            a.read_window(root,row)
            for bad in [dict(row,file='../bad'),dict(row,frames=True),dict(row,steady_count=1),dict(row,tail_count=1),dict(row,whole=dict(row['whole'],peak=.99))]:
                with self.assertRaises(ValueError):a.read_window(root,bad)
            p=root/row['file'];p.write_bytes(p.read_bytes()[:-4])
            with self.assertRaises(ValueError):a.read_window(root,row)

    def test_dc_and_ac_rejection(self):
        before={'name':'boat_light','steady':{'mean':.02,'ac_rms':.05}}
        a.compare_pair(before,{'steady':{'mean':.00001,'ac_rms':.05}})
        for mean,ac in [(.02,.05),(.00001,.04),(.0011,.05)]:
            with self.assertRaises(ValueError):a.compare_pair(before,{'steady':{'mean':mean,'ac_rms':ac}})

    def test_duplicate_json(self):
        with TemporaryDirectory() as tmp:
            p=Path(tmp)/'test.json'
            for bad in ['{"schema":1,"schema":2}','{"x":NaN}','{"x":Infinity}']:
                p.write_text(bad)
                with self.assertRaises(ValueError):a.unique_json(p)

if __name__=='__main__':unittest.main()
