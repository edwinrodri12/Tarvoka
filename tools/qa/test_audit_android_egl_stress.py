"""Synthetic completed-cycle fixtures and nested archive binding, not device tests."""
import io
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from zipfile import ZipFile

import audit_android_egl_stress as audit
import android_egl_resume_stress as producer
from test_android_egl_resume_stress import Device, fixture
import test_audit_android_current_egl as current_fixture


class TestDevice(Device):
    def await_frame(self,out,stage,pid,reference,changed):
        frame=super().await_frame(out,stage,pid,reference,changed)
        for i in (1,2):
            (out/f'{stage}-attempt-{i:02d}.png').write_bytes(frame.read_bytes())
        return frame


class NativeFixture:
    """Delegation contract only. Actual native auditor must replay PNG pixels."""
    qa=SimpleNamespace(PKG=Device.PKG)
    def __init__(self):
        self.calls=[]; self.focus_proof=self

    def validate(self,sample,pid,package):
        audit.require(sample==dict(pid=pid,activities='game',windows='game') and package==Device.PKG,'Mock focus invalid')

    def audit(self,root,recorded,expected,package):
        audit.require(set(recorded)==set(expected),'Mock focus inventory')
        for name,pid in expected.items():
            audit.require(recorded[name]==audit.hash_file(root/name),'Mock focus digest')
            self.validate(audit.obj(root/name),pid,package)
        return len(expected)

    def foreground_component(self,activities,windows):
        return Device().foreground_component(activities,windows)

    def background_component(self,raw):
        Device().background_component(raw)

    def verified_trace(self,root,stage,pid,reference,changed,*,require_hashes):
        self.calls.append((stage,pid,reference.name,changed,require_hashes))
        audit.require(reference.read_bytes()==b'frame','Mock reference')
        data=(root/(stage+'.png')).read_bytes()
        audit.require(data==b'frame','Mock visual failure')
        for i in (1,2):
            audit.require((root/f'{stage}-attempt-{i:02d}.png').read_bytes()==data,'Mock capture failure')
        return dict(samples=2,sha256=audit.sha(data),delta=0.)

    def expect_frame_focus(self,expected,root,stage,samples,pid,*,require_after):
        assert require_after
        for i in range(1,samples+1):
            for suffix in ('','-after'):
                expected[f'focus-{stage}-attempt-{i:02d}{suffix}.json']=pid
        expected[f'focus-{stage}-accepted.json']=pid


class StressAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.canonical=self.root/'canonical';self.stress=self.root/'stress'
        self.device=TestDevice(); fixture(self.canonical,self.device)
        self.apk_hash='a'*64;self.binding={'variant_sha256':self.apk_hash}
        p=self.canonical/'active-battle-receipt.json';r=audit.obj(p);r['apk_sha256']=self.apk_hash;producer.save_json(p,r)
        producer.stress(self.device,self.canonical,self.stress,3,pause=lambda _:None)
        self.experiment=dict(schema=1,status='PASS',phase='complete',apk_sha256=self.apk_hash,requested_cycles=3,completed_cycles=3,
                             stress_sha256=audit.hash_file(self.stress/'stress-summary.json'))
        self.native=NativeFixture()

    def verify(self):
        return audit.verify_cycles(self.native,self.canonical,self.stress,self.experiment,self.binding,3)

    def resummarize(self,transform=None,cycle=None):
        p=self.stress/'stress-summary.json';s=audit.obj(p)
        if cycle is not None:
            path=self.stress/f'cycle-{cycle:02d}'/'cycle.json';v=audit.obj(path);transform(v);producer.save_json(path,v)
            s['cycles'][cycle-1]['receipt_sha256']=audit.hash_file(path)
        elif transform:
            transform(s)
        producer.save_json(p,s);self.experiment['stress_sha256']=audit.hash_file(p)

    def test_completed_cycles_and_native_delegation(self):
        r=self.verify();self.assertEqual((r['completed_cycles'],r['focus_samples'],r['save_receipts'],r['capture_attempts']),(3,22,6,6))
        self.assertEqual(self.native.calls,[('battle-resumed','200','battle-third.png',False,True)]*3)

    def test_incomplete_experiment(self):
        self.experiment['completed_cycles']=2
        with self.assertRaisesRegex(ValueError,'Experiment incomplete'):self.verify()

    def test_failed_summary_even_with_current_digest(self):
        self.resummarize(lambda s:s.update(status='FAIL'))
        with self.assertRaisesRegex(ValueError,'Stress summary incomplete'):self.verify()

    def test_boolean_cycle_count_refused(self):
        self.resummarize(lambda s:s.update(requested_cycles=True))
        with self.assertRaises(ValueError):self.verify()

    def test_reordered_cycle_receipts(self):
        self.resummarize(lambda s:s['cycles'].reverse())
        with self.assertRaisesRegex(ValueError,'Cycle receipt order'):self.verify()

    def test_save_corruption(self):
        (self.stress/'cycle-02/auto.json').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Stress save bytes changed'):self.verify()

    def test_wrong_pid(self):
        (self.stress/'cycle-01/resume-pid.txt').write_text('999\n')
        with self.assertRaisesRegex(ValueError,'Stress PID continuity'):self.verify()

    def test_invalid_launch_even_with_new_receipt(self):
        p=self.stress/'cycle-01/resume-launch.txt';p.write_text('Status: error\n')
        self.resummarize(lambda i:i.update(launch_sha256=audit.hash_file(p)),cycle=1)
        with self.assertRaisesRegex(ValueError,'Unsuccessful stress launch'):self.verify()

    def test_forged_frame(self):
        (self.stress/'cycle-01/battle-resumed.png').write_bytes(b'black')
        with self.assertRaisesRegex(ValueError,'Mock visual failure'):self.verify()

    def test_missing_after_focus(self):
        self.resummarize(lambda i:i['focus'].pop('focus-battle-resumed-attempt-02-after.json'),cycle=1)
        with self.assertRaisesRegex(ValueError,'Mock focus inventory'):self.verify()

    def test_unexpected_capture(self):
        (self.stress/'cycle-01/extra.png').write_bytes(b'frame')
        with self.assertRaisesRegex(ValueError,'Unexpected cycle file inventory'):self.verify()

    def test_terminal_fatal_even_with_new_digest(self):
        p=self.stress/'final-logcat.txt';p.write_text('SCRIPT ERROR: broken')
        self.resummarize(lambda s:s['terminal'].update({'final-logcat.txt':audit.hash_file(p)}))
        with self.assertRaisesRegex(ValueError,'Stress runtime error'):self.verify()

    def test_nested_canonical_projection(self):
        helper=current_fixture.CurrentEglTests();helper.setUp();self.addCleanup(helper.doCleanups)
        original,matched,runtime=helper.fixture()
        nested={('runtime/'+n if n.startswith('android/') else n):v for n,v in runtime.items()}
        nested['runtime/stress/extra']=b'not canonical'
        target=self.root/'projection';target.mkdir()
        with ZipFile(io.BytesIO(current_fixture.pack(original))) as a,ZipFile(io.BytesIO(current_fixture.pack(matched))) as b,ZipFile(io.BytesIO(current_fixture.pack(nested))) as c:
            view=audit.CanonicalView(c)
            self.assertNotIn('runtime/stress/extra',view.namelist())
            report=audit.prepare(a,b,view,target,'a'*40,'control')
        self.assertEqual((target/'apk'/audit.APK).read_bytes(),matched['control.apk'])
        self.assertEqual(report['variant_sha256'],audit.sha(matched['control.apk']))


if __name__=='__main__':
    unittest.main()
