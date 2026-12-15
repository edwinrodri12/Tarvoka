"""Synthetic adapter/replay integration; no emulator or actual game here."""
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from PIL import Image
import active_lifecycle_contract as contract
import active_command_guard as command
import collect_android_3d_active as active
import command_geometry as measured_command
import collect_android_3d_calibration as pending
from test_active_lifecycle_contract import reference
from test_active_command_guard import native_image, png


def encode(value):
    return json.dumps(value, sort_keys=True).encode()


class SimulatedLegacy:
    def __init__(self, root):
        self.root=Path(root); self.ref=reference(); self.current='10'; self.surface='home'; self.stopped=False
        self.slots={}; self.calls=[]; self.component=pending.PKG+'/Game'; self.turn=0
        for name, point in self.ref['points'].items():
            point[:]=[.5,.5] if name.startswith('home') else [1370/1520,622/720]
        self.ref['points']['menu_after_first']=[1435/1520,42/720]
        self.ref['points']['save']=[450/1520,430/720]; self.ref['points']['resume']=[450/1520,260/720]
        colors=[(24,42,60),(20,160,20),(180,35,25),(200,190,30)]
        self.templates={tag:native_image(color).resize((2280,1080),Image.Resampling.BILINEAR) for tag,color in zip(command.TAGS,colors)}
        self.frames={s:png(self.templates[t]) for s,t in [('home','active_home'),('hud','active_battle_first'),('command','active_command')]}
        self.bars={'navigationBars':{'rect':[0,1014,2280,1080]}}
        self.row={'snapshot':'1,0,0,2280,1080,0,0,2280,1014','viewport':[0,0,1520,720], 'safe':[0,0,1520,1006/1.5], 'hud':[0,0,1520,1006/1.5], 'controls':{'end_turn_button':[1300,600,120,44],'menu_button':[1400,20,70,44],'objective_button':[20,20,70,44]}}
        self.command_row=dict(screen='command',snapshot=measured_command.SNAPSHOT,
            viewport=[0,0,1520,720],safe=[0,0,1520,1006/1.5],root=[0,0,1520,720],
            tabs=[12,70,1496,580],tab=0,controls={
                key:dict(rect=[300,y,400,56],clip=[12,70,1496,580],scroll=True,disabled=False)
                for key,y in [('save',400),('resume',230)]})
        self.command_logs=[]
        self.emit_command=True
    def setup_files(self):
        pending.write_json(self.root/'device.json',dict(qemu=['1'],abis='x86_64',sdk='36',page_size='4096',navigation_mode='2',initial_packages=''))
        (self.root/'install.txt').write_text('Success\n'); (self.root/'launcher.txt').write_text(self.component+'\n')
        pending.write_json(self.root/'startup-preflight.json',{'fixture':True})
    def pid(self):return self.current
    def focus(self,pid,path=None):
        if pid!=self.current:raise ValueError('wrong PID')
        row={'pid':pid,'activities':self.component,'windows':'synthetic'}
        if path:pending.write_json(path,row)
        return row
    def string(self,*args):
        if args[:3]==('shell','am','start'):
            if self.stopped:self.current='20';self.surface='home';self.stopped=False
            return 'Status: ok'
        if args[:3]==('shell','dumpsys','activity'):return 'background'
        if args[:4]==('shell','run-as',pending.PKG,'ls'):return '\n'.join(self.slots)
        if args[0]=='logcat':
            raw=json.dumps(dict(surface=self.surface,pid=self.current,row=self.row))
            return '\n'.join([raw]+[line for pid,line in self.command_logs if pid==self.current])
        raise ValueError('unexpected command '+repr(args))
    def adb(self,*args):
        if args==('exec-out','screencap','-p'):return self.frames[self.surface]
        if args[:4]==('shell','am','force-stop',pending.PKG):self.stopped=True;return b''
        if args==('shell','input','keyevent','KEYCODE_HOME'):return b''
        raise ValueError('unexpected adb '+repr(args))
    def record(self,name,point,pid,cancel):return dict(name=name,physical=[round(point[0]*2280),round(point[1]*1080)],pid=pid)
    def dispatch(self,action,adb,pid):
        if pid()!=action['pid']:raise ValueError('dispatch PID')
        name=action['name']; self.calls.append(name)
        if name in ('home','home_relaunch','resume'):self.surface='hud'
        elif name=='menu_after_first':
            self.surface='command'
            if self.emit_command:
                self.command_logs.extend([(self.current,f'I/TARVOKA_SAFE_INSETS( {self.current}): {measured_command.SNAPSHOT}'),
                    (self.current,f'I/godot  ( {self.current}): TARVOKA_SAFE_COMMAND '+json.dumps(self.command_row))])
        elif name=='save':self.slots[pending.MANUAL]=self.slots[pending.AUTO]
        else:
            self.turn+=1
            self.slots[pending.AUTO]=encode(self.ref[('after_first','after_second','after_third')[self.turn-1]])
    def wait_save(self,slot,state,root,stage):
        raw=self.slots[slot]
        if json.loads(raw)!=state:raise ValueError('wrong save')
        (root/(stage+'.json')).write_bytes(raw);return raw
    def snapshot(self,slot):return self.slots[slot]
    def confirm_stopped(self,root):
        if not self.stopped:raise ValueError('not stopped')
        for name,text in [('stopped-pid.txt',''),('stopped-pid-status.txt','1\n'),('stopped-pid-stderr.txt','')]: (root/name).write_text(text)
    def latest_hud(self,raw,pid):
        r=json.loads(raw.splitlines()[0])
        if r['surface']!='hud' or r['pid']!=pid:raise ValueError('wrong HUD')
        return r['row']
    def latest_menu(self,raw,pid):
        r=json.loads(raw.splitlines()[0])
        if r['surface']!='home' or r['pid']!=pid:raise ValueError('wrong menu')
        return {'screen':'home'}
    def menu_stable(self,pid,component,screen,timeout):
        raw=self.string('logcat');return raw,self.latest_menu(raw,pid),self.focus(pid)
    def manifest(self,root):return {p.name:active.admission.file_sha(p) for p in root.glob('focus-*.json')}
    def audit_focus(self,root,recorded,expected,package):
        if self.manifest(root)!=recorded or set(recorded)!=set(expected):raise ValueError('focus inventory')
        for name,pid in expected.items():
            if json.loads((root/name).read_bytes())['pid']!=pid:raise ValueError('wrong recorded PID')
    def terminal(self,root):return {n:active.admission.file_sha(root/n) for n in ('launcher.txt','background-activities.txt','background-pid.txt','stopped-pid.txt','stopped-pid-status.txt','stopped-pid-stderr.txt','events.txt','final-logcat.txt')}
    def modules(self):
        qa=SimpleNamespace(pid=self.pid,focus=self.focus,string=self.string,adb=self.adb,wait_save=self.wait_save,snapshot=self.snapshot,confirm_stopped=self.confirm_stopped,validate_stopped=lambda root:None)
        menu=SimpleNamespace(await_stable=self.menu_stable,latest=self.latest_menu,geometry=lambda row,w:{'continue':{'disabled':False,'hit':[8,8,2272,1006]}})
        phase=SimpleNamespace(latest=self.latest_hud)
        back=SimpleNamespace(action_record=self.record,dispatch=self.dispatch,require_foreground=lambda row,component:None,background_component=lambda raw:None,terminal_receipt=self.terminal)
        nav=SimpleNamespace(check=lambda windows,action:self.bars)
        startup=SimpleNamespace(validate_startup=lambda *args:None,validate_launches=lambda *args:None)
        focus=SimpleNamespace(manifest=self.manifest,audit=self.audit_focus)
        return qa,menu,phase,back,nav,startup,focus


class AdapterTests(unittest.TestCase):
    def test_collect_replay(self):
        with tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
            root=Path(tmp); fake=SimulatedLegacy(root);fake.setup_files()
            guard=command.CommandGuard(fake.templates,fake.ref)
            dev=active.ActiveDevice(root,root/'fixture.apk',fake.modules(),guard,fake.ref);dev.component=fake.component
            admitted={'apk_sha256':'a'*64,'payload_sha256':{'battle-reference.json':'b'*64}}
            pending.write_json(root/'admission.json',admitted)
            def sample_adb(*args, **kwargs):
                if args[:3] != ('shell','dumpsys','meminfo') or kwargs != {'timeout':12}:
                    raise ValueError('unexpected probe command')
                return (f'** MEMINFO in pid {args[3]} [{pending.PKG}] **\nTOTAL PSS: 140000 TOTAL RSS: 240000\n').encode()
            dev.metrics=pending.metrics.Probe(root,sample_adb,fake.pid)
            r=contract.run(dev,fake.ref);r.update(apk_sha256='a'*64,reference_sha256='b'*64,
                metrics_sha256=active.admission.file_sha(root/'metrics/samples.json'))
            pending.write_json(root/'active-calibration-receipt.json',r)
            self.assertEqual(fake.calls,list(contract.ACTIONS))
            result=active.replay(root,admitted,fake.ref,guard,fake.modules(),require_metrics=True)
            self.assertEqual((result['actions'],result['captures']),(8,19))
            self.assertIs(result['visual_approved'],False)
            self.assertEqual(result['metrics']['sampled'],8)
            self.assertEqual(result['metrics']['sampled_peak_pss_kib'],140000)
            self.assertEqual([x['pid'] for x in result['metrics']['samples']],['10']*6+['20']*2)
            sample=root/'metrics/home.meminfo.txt';old=sample.read_bytes();sample.write_bytes(old+b'forged')
            with self.assertRaises(ValueError):active.replay(root,admitted,fake.ref,guard,fake.modules(),require_metrics=True)
            sample.write_bytes(old)
            path=root/'save-before-layout.log';path.write_text('forged')
            with self.assertRaises(ValueError):active.replay(root,admitted,fake.ref,guard,fake.modules())
    def test_unmeasured_or_wrong_command_stops_before_save(self):
        for failure in ('absent','stale','shifted','disabled'):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
                root=Path(tmp);fake=SimulatedLegacy(root);fake.setup_files()
                if failure=='absent':fake.emit_command=False
                if failure=='stale':
                    fake.emit_command=False
                    fake.command_logs=[(fake.current,f'I/TARVOKA_SAFE_INSETS( {fake.current}): {measured_command.SNAPSHOT}'),
                        (fake.current,f'I/godot  ( {fake.current}): TARVOKA_SAFE_COMMAND '+json.dumps(fake.command_row))]
                if failure=='shifted':fake.command_row['controls']['save']['rect'][0]=800
                if failure=='disabled':fake.command_row['controls']['save']['disabled']=True
                guard=command.CommandGuard(fake.templates,fake.ref)
                dev=active.ActiveDevice(root,root/'fixture.apk',fake.modules(),guard,fake.ref);dev.component=fake.component
                with self.assertRaises(ValueError):contract.run(dev,fake.ref)
                self.assertEqual(fake.calls,['home','end_initial','menu_after_first'])
                self.assertNotIn(pending.MANUAL,fake.slots)

    def test_wrong_command_stops_before_save(self):
        with tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
            root=Path(tmp);fake=SimulatedLegacy(root);fake.setup_files()
            fake.frames['command']=fake.frames['hud']
            guard=command.CommandGuard(fake.templates,fake.ref)
            dev=active.ActiveDevice(root,root/'fixture.apk',fake.modules(),guard,fake.ref);dev.component=fake.component
            with self.assertRaises(ValueError):contract.run(dev,fake.ref)
            self.assertEqual(fake.calls,['home','end_initial','menu_after_first'])
            self.assertNotIn(pending.MANUAL,fake.slots)


if __name__=='__main__':unittest.main()
