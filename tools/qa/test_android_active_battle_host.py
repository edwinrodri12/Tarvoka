#!/usr/bin/env python3
"""Host-only controls for the active-battle harness; no emulated gameplay claim."""
import hashlib
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageDraw

import android_active_battle_lifecycle as qa
from android_battle_network import STAGES


def reference():
    states = [dict(version=1, faction=0, winner=-1, units=[dict(id='u1', pos=[i, 0])])
              for i in range(4)]
    return dict(schema=1, canvas=[1520, 720], physical=[2280, 1080],
                points={name: [(i+1)/10, .5] for i, name in enumerate(sorted(qa.POINTS))},
                **dict(zip(('initial', 'after_first', 'after_second', 'after_third'), states)))


def encoded(state):
    return json.dumps(state, sort_keys=True).encode()


class Clock:
    def __init__(self):
        self.now = 0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class FakeDevice:
    """Only simulates ADB responses, not Godot or Android execution."""
    def __init__(self, ref, fault=None):
        self.ref, self.fault = ref, fault
        self.files = {}
        self.screen = 'not-running'
        self.pid = '111'
        self.cold = False
        self.commands = []
        self.points = {(str(round(2280*x)), str(round(1080*y))): name
                       for name, (x,y) in ref['points'].items()}
        self.points[tuple(map(str,qa.ANDROID_2D_MENU))] = 'menu_after_first'

    def string(self, *args):
        self.commands.append(args)
        if args[:2] == ('shell', 'getprop'):
            return {'ro.kernel.qemu': '0' if self.fault == 'physical' else '1',
                    'ro.boot.qemu': '0', 'ro.product.cpu.abilist': 'x86_64,x86',
                    'ro.build.version.sdk': '33','sys.boot_completed':'0' if self.fault=='boot-unstable' else '1','init.svc.bootanim':'stopped'}[args[2]]
        if args[:4] == ('shell', 'pm', 'list', 'packages'):
            return 'package:'+qa.PKG if self.fault == 'preinstalled' else ''
        if args == ('shell','cmd','connectivity','airplane-mode'):
            return 'enabled'
        if args == ('shell','settings','get','global','wifi_on'):
            return '0'
        if args == ('shell','dumpsys','connectivity'):
            return 'Active default network: 123' if self.fault == 'reconnect-battle' and self.screen == 'battle' else 'Active default network: none'
        if args[0] == 'install':
            return 'Success'
        if args[:3] == ('shell', 'cmd', 'package'):
            return qa.PKG+'/.Game'
        if args[:3] == ('shell', 'am', 'start'):
            if self.screen == 'not-running':
                self.screen = 'home'
            elif self.screen == 'background':
                self.screen = 'battle'
                if self.fault == 'resume-pid':
                    self.pid = '222'
            elif self.screen == 'stopped':
                self.screen = 'home'
                self.cold = True
                if self.fault != 'cold-pid':
                    self.pid = '333'
                if self.fault == 'cold-clobber':
                    self.files[qa.AUTO] = encoded(self.ref['initial'])
            else:
                raise AssertionError('Unexpected launch: '+self.screen)
            return 'Status: ok'
        if args[:2] == ('shell', 'pidof'):
            if self.screen == 'stopped':
                if self.fault == 'stop-still-running': return self.pid
                if self.fault == 'stop-adb-error': raise subprocess.CalledProcessError(2,args)
                if self.fault == 'stop-empty-success': return ''
                if self.fault == 'stop-error-output': raise subprocess.CalledProcessError(1,args,output=b'error')
                if self.fault == 'stop-error-stderr': raise subprocess.CalledProcessError(1,args,stderr=b'error: device offline')
                raise subprocess.CalledProcessError(1,args,output=b'')
            return '' if self.screen=='not-running' else self.pid
        if args[:3] == ('shell', 'dumpsys', 'activity'):
            if self.screen == 'background' and self.fault == 'empty-background': return ''
            return ('mResumedActivity: com.android.launcher/.Home' if self.screen == 'background'
                    else 'mResumedActivity: '+qa.PKG+'/.Game')
        if args[:3] == ('shell', 'dumpsys', 'window'):
            return 'mCurrentFocus=Window{ launcher/.Home}' if self.screen=='not-running' else 'mCurrentFocus=Window{ '+qa.PKG+'/.Game}'
        if args[:2] == ('logcat', '-d'):
            if '-b' not in args and self.fault == 'runtime': return 'SCRIPT ERROR: fixture'
            if '-b' not in args and self.fault == 'log-failure': raise subprocess.CalledProcessError(2,args)
            return 'am_anr '+qa.PKG if self.fault == 'anr' and '-b' in args else ''
        raise AssertionError('Unexpected string: '+repr(args))

    def adb(self, *args, **kwargs):
        self.commands.append(args)
        if args==('shell','am','wait-for-broadcast-idle'):
            assert kwargs=={'timeout':qa.startup_proof.BROADCAST_TIMEOUT_SECONDS}
            if self.fault=='broadcast-timeout':
                raise subprocess.TimeoutExpired(args,kwargs['timeout'],output=b'Waiting for queue background',stderr=b'partial stderr')
            if self.fault=='broadcast-error':
                raise subprocess.CalledProcessError(1,args,output=b'busy',stderr=b'device offline')
            return b'not idle' if self.fault=='broadcast-busy' else b'All broadcast queues are idle!\n'
        if args == ('exec-out', 'screencap', '-p'):
            if self.fault == 'pid-before-input': self.pid='999'
            return b'fake-screen-' + self.screen.encode()
        if args[:4] == ('exec-out', 'run-as', qa.PKG, 'cat'):
            name = args[4].split('/')[-1]
            if name not in self.files:
                raise subprocess.CalledProcessError(1, args)
            return self.files[name]
        if args[:3] == ('shell', 'input', 'tap'):
            name = self.points[args[3:5]]
            expected = {'home':'home','end_initial':'battle','menu_after_first':'battle',
                        'save':'command','resume':'command','end_after_first':'battle',
                        'home_relaunch':'home','end_relaunch':'battle'}[name]
            if self.screen != expected:
                raise AssertionError(f'{name} on {self.screen}')
            if name in ('home','home_relaunch','resume'):
                self.screen = 'battle'
            elif name == 'menu_after_first':
                self.screen = 'command'
            elif name == 'save':
                self.files[qa.MANUAL] = self.files[qa.AUTO]
            elif name == 'end_initial':
                self.files[qa.AUTO] = encoded(self.ref['initial' if self.fault == 'stale-first' else 'after_first'])
            elif name == 'end_after_first':
                self.files[qa.AUTO] = encoded(self.ref['after_second'])
                if self.fault == 'manual-clobber':
                    self.files[qa.MANUAL] = self.files[qa.AUTO]
            elif name == 'end_relaunch':
                self.files[qa.AUTO] = encoded(self.ref['after_third'])
            return b''
        if args[:3] == ('shell', 'input', 'keyevent'):
            self.screen = 'background'
            return b''
        if args[:3] == ('shell', 'am', 'force-stop'):
            self.screen = 'stopped'
            return b''
        if args in (('shell','cmd','connectivity','airplane-mode','enable'),
                    ('shell','svc','wifi','disable'),('shell','svc','data','disable')):
            return b''
        if args[:3] == ('shell', 'settings', 'put') or args == ('logcat', '-c'):
            return b''
        raise AssertionError('Unexpected adb: '+repr(args))

    def frame(self, out, stage, expected_pid, reference=None, changed=False):
        qa.focus(expected_pid)
        expected = ('home' if stage in ('launch','cold-home') else
                    'command' if stage == 'command' else 'battle')
        if self.screen != expected:
            raise AssertionError(f'Wrong mocked screen {self.screen}: {stage}')
        path = out / (stage+'.png')
        path.write_bytes(self.screen.encode())
        return path


class ActiveHostTests(unittest.TestCase):
    def test_reference_rejects_bad_geometry_points_and_states(self):
        with tempfile.TemporaryDirectory() as temp:
            p = Path(temp)/'ref.json'
            for mutation in ('geometry','missing','edge','boolean','stale','winner'):
                ref = reference()
                if mutation == 'geometry': ref['physical'] = [1280,720]
                elif mutation == 'missing': ref['points'].pop('save')
                elif mutation == 'edge': ref['points']['save'] = [1,.5]
                elif mutation == 'boolean': ref['points']['save'] = [True,.5]
                elif mutation == 'stale': ref['after_second'] = ref['after_first']
                elif mutation == 'winner': ref['after_first']['winner'] = 0
                p.write_text(json.dumps(ref))
                with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                    qa.load_reference(p)
            p.write_text(json.dumps(reference()))
            self.assertEqual(qa.load_reference(p),reference())

    def test_consecutive_frames_reset_after_bad_sample(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            clock = Clock()
            good = {'width':2280,'height':1080}
            with patch.object(qa,'focus'), patch.object(qa,'adb',return_value=b'fake-png'), \
                 patch.object(qa,'inspect',return_value=good), \
                 patch.object(qa,'surface_evidence',return_value={'map_green':.5,'battle_title_gold':.04}), \
                 patch.object(qa,'difference_fraction',side_effect=[.2,.01,.2,.2]), \
                 patch.object(qa.time,'monotonic',clock.monotonic), patch.object(qa.time,'sleep',clock.sleep):
                path = qa.await_frame(root,'stage','111',root/'ref.png',changed=True)
            self.assertTrue(path.exists())
            trace=json.loads((root/'stage-trace.json').read_text())
            self.assertEqual([x['status'] for x in trace], ['READY','REJECT','READY','READY'])

    def test_capture_pid_change_cannot_certify_even_first_sample(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);clock=Clock();device=FakeDevice(reference(),"pid-before-input")
            device.screen="home"
            with patch.object(qa,"adb",device.adb),patch.object(qa,"string",device.string), \
                 patch.object(qa.time,"monotonic",clock.monotonic),patch.object(qa.time,"sleep",clock.sleep):
                with self.assertRaisesRegex(ValueError,"process identity"):
                    qa.await_frame(root,"launch","111")
            self.assertTrue((root/"launch-attempt-01.png").exists())
            self.assertTrue((root/"focus-launch-attempt-01-after.json").exists())
            self.assertFalse((root/"launch.png").exists())
            self.assertFalse((root/"launch-trace.json").exists())

    def test_wrong_viewport_never_passes(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp); clock = Clock()
            with patch.object(qa,'focus'), patch.object(qa,'adb',return_value=b'fake-png'), \
                 patch.object(qa,'inspect',return_value={'width':1280,'height':720}), \
                 patch.object(qa.time,'monotonic',clock.monotonic), patch.object(qa.time,'sleep',clock.sleep):
                with self.assertRaisesRegex(ValueError,'Surface did not recover'):
                    qa.await_frame(root,'stage','111')
            self.assertFalse((root/'stage.png').exists())

    def test_stale_or_malformed_save_does_not_pass_until_correct(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); clock=Clock(); expected={'version':1,'units':[1]}; data=encoded(expected)
            with patch.object(qa,'snapshot',side_effect=[b'bad JSON',encoded({'version':1,'units':[0]}),data]), \
                 patch.object(qa.time,'monotonic',clock.monotonic), patch.object(qa.time,'sleep',clock.sleep):
                self.assertEqual(qa.wait_save(qa.AUTO,expected,root,'save'),data)
            self.assertEqual((root/'save.json').read_bytes(),data)

    def test_snapshot_rejects_cat_output_and_non_object_json(self):
        for bad in (b'', b'cat: file not found', b'[]', b'null', b'0', b' '*262145):
            with self.subTest(data=bad[:24]), patch.object(qa,'adb',return_value=bad):
                with self.assertRaises(ValueError): qa.snapshot(qa.MANUAL)
        good=encoded(reference()['after_first'])
        with patch.object(qa,'adb',return_value=good):
            self.assertEqual(qa.snapshot(qa.MANUAL),good)

    def test_real_archive_surface_measurements_reject_both_battle_cameras(self):
        # Measurements from the actual failed run 49049584752, artifact
        # 16649231467. In particular the alleged "command" was the 3D map.
        for green,title,end,left in ((.6224305556,.0772222222,.0990277778,.0465972222),
                                    (.4407638889,.0334027778,.0375694444,.0026388889)):
            marks=dict(map_green=green,battle_title_gold=title,battle_end_gold=end,left_title_gold=left,command_resume_gold=0)
            qa.require_surface('battle-first',marks)
            with self.assertRaisesRegex(ValueError,'Command identity missing'):
                qa.require_surface('command',marks)

    def test_pixel_surface_probe_detects_training_map(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/'image.png'
            image=Image.new('RGB',(2280,1080),(10,25,40))
            draw=ImageDraw.Draw(image)
            draw.rectangle((600,200,1700,850),fill=(66,110,75))
            draw.rectangle((1000,20,1300,70),fill=(241,213,140))
            image.save(p)
            marks=qa.surface_evidence(p)
            qa.require_surface('battle-first',marks)
            with self.assertRaises(ValueError): qa.require_surface('command',marks)
            image=Image.new('RGB',(2280,1080),(10,25,40))
            draw=ImageDraw.Draw(image)
            draw.rectangle((30,20,550,50),fill=(241,213,140))
            draw.rectangle((50,320,1100,385),fill=(241,213,140))
            image.save(p)
            marks=qa.surface_evidence(p)
            qa.require_surface('command',marks)
            with self.assertRaises(ValueError): qa.require_surface('battle-first',marks)

    def test_real_home_and_command_measurements_are_not_interchangeable(self):
        # Accepted actual archive 16652728937. Home does not expose the
        # wide gold Resume Battle strip of the command screen.
        home=dict(map_green=.016111,battle_title_gold=0,battle_end_gold=0,
                  left_title_gold=.039514,command_resume_gold=.000694)
        command=dict(map_green=.027708,battle_title_gold=0,battle_end_gold=0,
                     left_title_gold=.084861,command_resume_gold=.065486)
        qa.require_surface('launch',home)
        qa.require_surface('cold-home',home)
        qa.require_surface('command',command)
        with self.assertRaisesRegex(ValueError,'Command identity missing'):
            qa.require_surface('command',home)
        with self.assertRaisesRegex(ValueError,'Home identity missing'):
            qa.require_surface('cold-home',command)

    def test_command_hud_rejects_retained_distinctive_controls(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);battle=root/"battle.png";command=root/"command.png"
            im=Image.new("RGB",(2280,1080),(10,25,40))
            draw=ImageDraw.Draw(im)
            for box in qa.COMMAND_HUD_REGIONS.values():
                draw.rectangle(box,fill=(20,130,190))
            im.save(battle)
            im.save(command)
            with self.assertRaisesRegex(ValueError,"Tactical HUD overlaps command center"):
                qa.command_hud_clear(battle,command)
            clean=Image.new("RGB",(2280,1080),(10,25,40))
            clean.save(command)
            result=qa.command_hud_clear(battle,command)
            self.assertEqual(set(result),set(qa.COMMAND_HUD_REGIONS))
            self.assertTrue(all(row["retained_fraction"]==0 for row in result.values()))
            clean.save(battle)
            with self.assertRaisesRegex(ValueError,"Missing battle HUD reference"):
                qa.command_hud_clear(battle,command)

    def exercise(self, fault=None, message=None, network_mode='normal'):
        ref=reference(); device=FakeDevice(ref,fault); clock=Clock()
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); path=root/'ref.json'; apk=root/'test.apk'; out=root/'out'
            path.write_text(json.dumps(ref)); apk.write_bytes(b'APK fixture, not an Android package')
            with patch.object(qa,'string',device.string), patch.object(qa,'adb',device.adb), \
                 patch.object(qa,'await_frame',device.frame), patch.object(qa.time,'monotonic',clock.monotonic), \
                 patch.object(qa.time,'sleep',clock.sleep):
                if fault:
                    error = subprocess.CalledProcessError if fault == 'log-failure' else ValueError
                    with self.assertRaisesRegex(error,message): qa.run(apk,path,out,network_mode)
                    self.assertFalse((out/'active-battle-receipt.json').exists())
                else:
                    qa.run(apk,path,out,network_mode)
                    receipt=json.loads((out/'active-battle-receipt.json').read_text())
                    self.assertEqual(receipt['original_pid'],'111')
                    self.assertEqual(receipt['cold_pid'],'333')
                    self.assertEqual(receipt['schema'],6)
                    self.assertEqual(receipt['terminal_evidence'],qa.terminal_receipt(out))
                    self.assertEqual((out/'stopped-pid-status.txt').read_text().strip(),'1')
                    self.assertEqual((out/'stopped-pid.txt').read_bytes(),b'')
                    self.assertEqual(json.loads((out/'focus-final.json').read_text())['pid'],'333')
                    self.assertEqual(receipt['startup_sha256'],hashlib.sha256((out/'startup-preflight.json').read_bytes()).hexdigest())
                    self.assertEqual(len(receipt['focus']),17)
                    self.assertTrue(all((out/name).is_file() for name in receipt['focus']))
                    self.assertEqual(receipt['network']['mode'],network_mode)
                    self.assertEqual(tuple(receipt['network']['snapshots']),STAGES if network_mode=='offline' else ())
                    for name,key in (('resume-auto','after_first'),('resume-manual','after_first'),
                                     ('second-manual','after_first'),('cold-auto','after_second'),
                                     ('cold-manual','after_first'),('third-manual','after_first')):
                        raw=(out/(name+'.json')).read_bytes()
                        self.assertEqual(json.loads(raw),ref[key])
                        self.assertEqual(receipt['checkpoints'][name],hashlib.sha256(raw).hexdigest())
                    self.assertEqual(receipt['saves']['manual'],hashlib.sha256(encoded(ref['after_first'])).hexdigest())
                    self.assertEqual(receipt['saves']['third'],hashlib.sha256(encoded(ref['after_third'])).hexdigest())
                    menu = json.loads((out/'menu_after_first-tap.json').read_text())
                    self.assertEqual(menu['physical'],list(qa.ANDROID_2D_MENU))
                    self.assertNotEqual(menu['physical'],[round(ref['points']['menu_after_first'][0]*2280),
                                                         round(ref['points']['menu_after_first'][1]*1080)])
                    self.assertEqual((out/'menu_after_first-before-tap.png').read_bytes(),b'fake-screen-battle')
                    self.assertEqual((out/'menu_after_first-after-tap.png').read_bytes(),b'fake-screen-command')
            if fault in ('broadcast-timeout','broadcast-error'):
                self.assertFalse(any(c[:3]==('shell','am','start') for c in device.commands))
                self.assertEqual(device.commands.count(('shell','am','wait-for-broadcast-idle')),1)
                failure=json.loads((out/'startup-broadcast-failure.json').read_text())
                self.assertEqual(failure['limit_seconds'],180)
                self.assertEqual(failure['kind'],'timeout' if fault=='broadcast-timeout' else 'command_error')
                self.assertEqual(failure['stdout'],'Waiting for queue background' if fault=='broadcast-timeout' else 'busy')
                self.assertEqual(failure['stderr'],'partial stderr' if fault=='broadcast-timeout' else 'device offline')
                self.assertEqual(json.loads((out/'startup-preflight.json').read_text())['samples'],[])
            if fault in ('physical','preinstalled'):
                self.assertFalse(any(c[0]=='install' for c in device.commands))
            if fault in ('physical','preinstalled') or network_mode=='normal':
                self.assertFalse(any(c[:3]==('shell','svc','wifi') or c[:3]==('shell','svc','data') or c[:3]==('shell','cmd','connectivity') for c in device.commands))
            self.assertFalse(any(c[:3]==('shell','pm','clear') or c[0]=='uninstall' for c in device.commands))

    def test_full_mock_success(self): self.exercise()
    def test_full_mock_offline(self): self.exercise(network_mode='offline')
    def test_reconnect_during_battle(self): self.exercise('reconnect-battle','Offline proof failed at after-tap-home','offline')
    def test_offline_refuses_physical(self): self.exercise('physical','Refusing non-QA emulator','offline')
    def test_offline_refuses_preinstalled(self): self.exercise('preinstalled','Refusing existing package','offline')
    def test_refuses_physical(self): self.exercise('physical','Refusing non-QA emulator')
    def test_broadcast_busy(self): self.exercise('broadcast-busy','Install broadcasts did not settle')
    def test_broadcast_timeout(self): self.exercise('broadcast-timeout','Install broadcast synchronization failed: timeout')
    def test_broadcast_error(self): self.exercise('broadcast-error','Install broadcast synchronization failed: command_error')
    def test_boot_unstable(self): self.exercise('boot-unstable','Emulator startup did not stabilize')
    def test_refuses_existing_package(self): self.exercise('preinstalled','Refusing existing package')
    def test_stale_first_turn(self): self.exercise('stale-first','Expected actual on-device save never appeared')
    def test_resume_pid_change(self): self.exercise('resume-pid','Resume restarted game')
    def test_manual_overwritten(self): self.exercise('manual-clobber','Second turn changed manual slot')
    def test_cold_pid_reused(self): self.exercise('cold-pid','Cold relaunch retained previous PID')
    def test_cold_save_clobbered(self): self.exercise('cold-clobber','Cold launch changed checkpoint')
    def test_detects_anr(self): self.exercise('anr','Crash or ANR')
    def test_missing_background(self): self.exercise('empty-background','foreign background activity')
    def test_stop_still_running(self): self.exercise('stop-still-running','Force-stop absence not confirmed')
    def test_stop_adb_error(self): self.exercise('stop-adb-error','Force-stop absence not confirmed')
    def test_stop_empty_success(self): self.exercise('stop-empty-success','Force-stop absence not confirmed')
    def test_stop_error_output(self): self.exercise('stop-error-output','Force-stop absence not confirmed')
    def test_stop_error_stderr(self): self.exercise('stop-error-stderr','Force-stop absence not confirmed')
    def test_final_runtime_error(self): self.exercise('runtime','Runtime error in emulator log')
    def test_final_log_failure(self): self.exercise('log-failure','non-zero exit status 2')
    def test_pid_before_input(self): self.exercise('pid-before-input','Process changed immediately before battle input')
    def test_refuses_reused_evidence(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); path=root/'ref.json'; out=root/'out'; out.mkdir()
            path.write_text(json.dumps(reference()))
            old=out/'active-battle-receipt.json'; old.write_text('historical')
            with patch.object(qa,'adb') as adb, patch.object(qa,'string') as string:
                with self.assertRaisesRegex(ValueError,'Refusing existing active-battle evidence directory'):
                    qa.run(root/'apk',path,out)
                adb.assert_not_called(); string.assert_not_called()
            self.assertEqual(old.read_text(),'historical')


if __name__ == '__main__':
    unittest.main()
