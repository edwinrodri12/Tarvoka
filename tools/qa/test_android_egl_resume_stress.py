"""Synthetic device facade verifies repeated-resume orchestration, not rendering."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import android_egl_resume_stress as qa


class Device:
    PKG = 'com.edwinrodri12.tarvoka.playableqa'
    AUTO = 'auto-slot'; MANUAL = 'manual-slot'
    def __init__(self, fault=None):
        self.fault=fault; self.cycle=0; self.background=False; self.commands=[]
        self.component=self.PKG+'/com.godot.game.GodotApp'

    def pid(self):
        return '999' if self.fault=='pid' and self.background else '200'

    def snapshot(self, slot):
        if self.fault=='save' and self.cycle>=1 and not self.background:
            return b'changed'
        return b'auto-third' if slot==self.AUTO else b'manual-first'

    def focus(self,pid,path):
        if self.background or self.pid()!=pid:
            raise ValueError('Mock foreground/focus failure')
        result=dict(pid=pid,activities='game',windows='game')
        qa.save_json(path,result); return result

    def foreground_component(self,activities,windows):
        return self.component if activities==windows=='game' else 'other'

    def adb(self,*args):
        self.commands.append(args)
        if args==('shell','input','keyevent','KEYCODE_HOME'):
            self.cycle+=1; self.background=True
        else:
            raise AssertionError(args)

    def background_component(self,activities):
        if activities!='launcher':raise ValueError('Mock background failure')

    def string(self,*args):
        self.commands.append(args)
        if args==('shell','dumpsys','activity','activities'):
            return 'game' if self.fault=='background' else 'launcher'
        if args==('shell','am','start','-W','-n',self.component):
            self.background=False
            return 'Status: bad' if self.fault=='launch' else 'Status: ok'
        if args==('logcat','-d','-b','events','-v','brief'):
            return 'am_anr '+self.PKG if self.fault=='anr' else 'events'
        if args==('logcat','-d','-v','brief'):
            if self.fault=='log-read':raise OSError('Mock log read failure')
            return 'SCRIPT ERROR: broken' if self.fault=='fatal' else 'runtime log'
        raise AssertionError(args)

    def await_frame(self,out,stage,pid,reference,changed):
        assert stage=='battle-resumed' and pid=='200' and not changed
        assert reference.name=='battle-third.png' and reference.read_bytes()==b'frame'
        if self.fault=='surface' and self.cycle==2:
            qa.save_json(out/(stage+'-trace.json'),[{'status':'REJECT'}])
            raise ValueError('Surface did not recover: '+stage)
        for i in (1,2):
            self.focus(pid,out/f'focus-{stage}-attempt-{i:02d}.json')
            self.focus(pid,out/f'focus-{stage}-attempt-{i:02d}-after.json')
        self.focus(pid,out/f'focus-{stage}-accepted.json')
        qa.save_json(out/(stage+'-trace.json'),[{'status':'READY'},{'status':'READY'}])
        result=out/(stage+'.png'); result.write_bytes(b'frame'); return result

    def run(self,apk,reference,out,network_mode):
        assert network_mode=='normal'
        if self.fault=='baseline':raise ValueError('Canonical failure')
        fixture(out,self)


def fixture(root,device):
    root.mkdir()
    (root/'launcher.txt').write_text(device.component)
    (root/'third-auto.json').write_bytes(b'auto-third')
    (root/'first-manual.json').write_bytes(b'manual-first')
    (root/'battle-third.png').write_bytes(b'frame')
    qa.save_json(root/'active-battle-receipt.json',dict(schema=6,status='PASS',physical_phone=False,
        network={'mode':'normal','snapshots':{}},cold_pid='200',original_pid='100',
        saves={'third':qa.sha(root/'third-auto.json'),'manual':qa.sha(root/'first-manual.json')}))


class ResumeStressTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.canonical=self.root/'canonical';self.out=self.root/'stress'
        fixture(self.canonical,Device())

    def run_stress(self,fault=None,cycles=3):
        return qa.stress(Device(fault),self.canonical,self.out,cycles,pause=lambda _:None)

    def report(self):
        return json.loads((self.out/'stress-summary.json').read_text())

    def test_three_same_process_cycles(self):
        device=Device(); original={p.name:qa.sha(p) for p in self.canonical.iterdir()}
        result=qa.stress(device,self.canonical,self.out,3,pause=lambda _:None)
        self.assertEqual(result['status'],'PASS');self.assertEqual(result['completed_cycles'],3)
        self.assertEqual(device.commands.count(('shell','input','keyevent','KEYCODE_HOME')),3)
        self.assertEqual(original,{p.name:qa.sha(p) for p in self.canonical.iterdir()})
        for i,record in enumerate(result['cycles'],1):
            cycle=self.out/f'cycle-{i:02d}';item=json.loads((cycle/'cycle.json').read_text())
            self.assertEqual(record['receipt_sha256'],qa.sha(cycle/'cycle.json'))
            self.assertEqual((item['pid'],item['attempts'],len(item['focus'])),('200',2,7))
            self.assertEqual(item['auto_sha256'],result['auto_sha256'])
            self.assertEqual(item['manual_sha256'],result['manual_sha256'])
        self.assertEqual(result,self.report())

    def test_second_surface_failure_retains_first_cycle(self):
        with self.assertRaisesRegex(ValueError,'Surface did not recover'):self.run_stress('surface')
        r=self.report();self.assertEqual((r['status'],r['completed_cycles'],r['current_cycle']),('FAIL',1,2))
        self.assertTrue((self.out/'cycle-01/cycle.json').is_file())
        self.assertFalse((self.out/'cycle-02/cycle.json').exists())
        self.assertTrue((self.out/'final-logcat.txt').is_file())

    def test_save_change_fails(self):
        with self.assertRaisesRegex(ValueError,'Committed save changed'):self.run_stress('save')
        self.assertEqual(self.report()['completed_cycles'],0)
        self.assertEqual((self.out/'cycle-01/auto.json').read_bytes(),b'changed')

    def test_pid_change_fails(self):
        with self.assertRaisesRegex(ValueError,'background changed process'):self.run_stress('pid')
        self.assertEqual(self.report()['status'],'FAIL')

    def test_background_not_confirmed_fails(self):
        with self.assertRaisesRegex(ValueError,'background failure'):self.run_stress('background')
        self.assertEqual(self.report()['completed_cycles'],0)

    def test_launch_failure(self):
        with self.assertRaisesRegex(ValueError,'Stress launch failed'):self.run_stress('launch')
        self.assertEqual(self.report()['status'],'FAIL')

    def test_fatal_after_cycles_fails(self):
        with self.assertRaisesRegex(ValueError,'Stress runtime error'):self.run_stress('fatal')
        self.assertEqual((self.report()['status'],self.report()['completed_cycles']),('FAIL',3))

    def test_anr_after_cycles_fails(self):
        with self.assertRaisesRegex(ValueError,'Stress game crash or ANR'):self.run_stress('anr')
        self.assertEqual(self.report()['status'],'FAIL')

    def test_log_read_failure_is_not_pass(self):
        with self.assertRaisesRegex(OSError,'Mock log read failure'):self.run_stress('log-read')
        self.assertEqual(self.report()['status'],'FAIL')
        self.assertIn('final-logcat.txt',self.report()['diagnostic_errors'])

    def test_legacy_canonical_refused_before_input(self):
        p=self.canonical/'active-battle-receipt.json';value=json.loads(p.read_text());value['schema']=3;qa.save_json(p,value)
        device=Device()
        with self.assertRaisesRegex(ValueError,'Canonical normal runtime'):qa.stress(device,self.canonical,self.out,3,pause=lambda _:None)
        self.assertFalse(any(c[:3]==('shell','input','keyevent') for c in device.commands))

    def test_stale_directory_and_invalid_count(self):
        for count in (0,11,True):
            with self.assertRaisesRegex(ValueError,'Stress cycles'):self.run_stress(cycles=count)
        self.out.mkdir()
        with self.assertRaises(FileExistsError):self.run_stress()

    def test_execute_invalid_count_refused_before_baseline(self):
        with self.assertRaisesRegex(ValueError,'Stress cycles'):qa.execute(Device(),self.root/'apk',self.root/'ref',self.out,0)
        self.assertFalse(self.out.exists())

    def test_execute_canonical_failure_is_not_stress_pass(self):
        apk=self.root/'apk';apk.write_bytes(b'apk')
        with self.assertRaisesRegex(ValueError,'Canonical failure'):qa.execute(Device('baseline'),apk,self.root/'ref',self.out,3)
        r=json.loads((self.out/'experiment.json').read_text())
        self.assertEqual((r['status'],r['phase']),('FAIL','canonical'))
        self.assertFalse((self.out/'stress').exists())

    def test_execute_preserves_canonical_handoff(self):
        apk=self.root/'apk';apk.write_bytes(b'apk')
        original=qa.stress
        with patch.object(qa,'stress',side_effect=lambda a,b,c,d:original(a,b,c,d,pause=lambda _:None)):
            r=qa.execute(Device(),apk,self.root/'ref',self.out,2)
        self.assertEqual((r['status'],r['phase'],r['completed_cycles']),('PASS','complete',2))
        self.assertEqual(r['stress_sha256'],qa.sha(self.out/'stress/stress-summary.json'))


if __name__ == '__main__':
    unittest.main()
