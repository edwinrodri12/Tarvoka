"""Host-only controls for pre-touch denial, focus and archived receipt replay."""
import json
from unittest.mock import patch
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image
from check_android_menu_identity import TEMPLATES, VIEWPORT, unpack_mask
from check_android_menu_tap import PACKAGE, POINTS, replay, replay_system_back, touch


def render(path, target):
    image = Image.new('RGB', VIEWPORT, (10, 20, 32))
    for _, box, color, size, encoded in TEMPLATES[target]:
        mask = Image.new('L', size)
        for xy in unpack_mask(encoded, size):
            mask.putpixel(xy, 255)
        mask = mask.resize((box[2]-box[0], box[3]-box[1]), Image.Resampling.NEAREST)
        image.paste((235,235,235) if color == 'white' else (240,195,40), box, mask)
    image.save(path)


class Device:
    def __init__(self, png, fault=None):
        self.png, self.fault = png, fault
        self.calls = []
        self.captured = False

    def __call__(self, *args):
        self.calls.append(args)
        if args[:2] == ('shell', 'getprop'):
            return {'ro.kernel.qemu': b'0' if self.fault == 'physical' else b'1',
                    'ro.boot.qemu': b'0', 'ro.product.cpu.abilist': b'x86_64,x86',
                    'ro.build.version.sdk': b'36' if self.fault == 'api36' else b'33'}[args[2]]
        if args[:2] == ('shell','pidof'):
            return b'222' if self.captured and self.fault == 'pid' else b'111'
        if args[:3] == ('shell','dumpsys','activity'):
            return ('topResumedActivity=other/.Home' if self.fault == 'activity'
                    else 'topResumedActivity=' + PACKAGE + '/.Game').encode()
        if args[:3] == ('shell','dumpsys','window'):
            if self.fault == 'focus' or (self.captured and self.fault == 'late-focus'):
                return b'mCurrentFocus=Window{other/.Home}'
            if self.fault == 'anr':
                return ('mCurrentFocus=Window{Application Not Responding: '+PACKAGE+'/.Game}').encode()
            return ('mCurrentFocus=Window{1 '+PACKAGE+'/.Game}').encode()
        if args == ('exec-out','screencap','-p'):
            self.captured = True
            return self.png.read_bytes()
        if args[:3] == ('shell','input','tap') or args == ('shell','input','keyevent','KEYCODE_BACK'):
            if self.fault == 'dispatch':
                raise subprocess.CalledProcessError(1, args)
            return b''
        raise AssertionError(args)

    @property
    def taps(self):
        return [c for c in self.calls if c[:3] == ('shell','input','tap')]


class MenuTapTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for target in TEMPLATES:
            render(self.root/(target+'.png'),target)

    def test_both_touches(self):
        for target,point in POINTS.items():
            device = Device(self.root/(target+'.png'))
            result = touch(self.root,target,'111',device)
            self.assertEqual(result['physical'],list(point))
            self.assertEqual(device.taps,[('shell','input','tap',*map(str,point))])
            self.assertEqual(device.calls[-1],device.taps[0])

    def test_api36_requires_explicit_profile_before_action(self):
        for configured,actual,ok in (("33","api36",False),("36",None,False),
                                    ("36","api36",True),("34","api36",False)):
            with self.subTest(configured=configured,actual=actual):
                d=Device(self.root/'home.png',actual)
                with patch.dict("os.environ",{"TARVOKA_QA_EXPECTED_SDK":configured}):
                    if ok:
                        touch(self.root,'home','111',d)
                        self.assertEqual(len(d.taps),1)
                    else:
                        with self.assertRaises(ValueError):touch(self.root,'home','111',d)
                        self.assertFalse(d.taps)
                        self.assertFalse((self.root/'pre-tap-home.json').exists())

    def test_wrong_screen_denied(self):
        for target in POINTS:
            for wrong in set(TEMPLATES)-{target}:
                with self.subTest(target=target,wrong=wrong):
                    device = Device(self.root/(wrong+'.png'))
                    with self.assertRaises(ValueError): touch(self.root,target,'111',device)
                    self.assertFalse(device.taps)
                    self.assertFalse((self.root/f'pre-tap-{target}.json').exists())

    def test_focus_and_process_denied(self):
        for fault in ('physical','activity','focus','late-focus','pid','anr'):
            with self.subTest(fault=fault):
                device = Device(self.root/'home.png',fault)
                with self.assertRaises(ValueError): touch(self.root,'home','111',device)
                self.assertFalse(device.taps)

    def test_system_back_is_fixed_to_settings(self):
        device = Device(self.root/'settings.png')
        result = touch(self.root,'settings','111',device,system_back=True)
        self.assertEqual(device.calls[-1],('shell','input','keyevent','KEYCODE_BACK'))
        self.assertEqual(result['method'],'KEYCODE_BACK')
        self.assertIsNone(result['physical'])
        self.assertFalse(device.taps)
        wrong = Device(self.root/'home.png')
        with self.assertRaisesRegex(ValueError,'only permitted from Settings'):
            touch(self.root,'home','111',wrong,system_back=True)
        self.assertFalse(wrong.calls)

    def test_dispatch_failure_cannot_leave_success_receipt(self):
        for target,back in (('home',False),('settings',True)):
            path = self.root/f'pre-tap-{target}.json'
            touch(self.root,target,'111',Device(self.root/(target+'.png')),system_back=back)
            self.assertTrue(path.exists())
            with self.subTest(target=target), self.assertRaises(subprocess.CalledProcessError):
                touch(self.root,target,'111',Device(self.root/(target+'.png'),'dispatch'),system_back=back)
            self.assertFalse(path.exists())

    def test_back_replay_rejects_tap_substitution(self):
        touch(self.root,'home','111',Device(self.root/'home.png'))
        touch(self.root,'settings','111',Device(self.root/'settings.png'),system_back=True)
        self.assertEqual(replay_system_back(self.root,'111')['settings']['method'],'KEYCODE_BACK')
        touch(self.root,'settings','111',Device(self.root/'settings.png'))
        with self.assertRaisesRegex(ValueError,'System Back pre-action receipt mismatch'):
            replay_system_back(self.root,'111')

    def test_replay_and_mutations(self):
        (self.root/'launch-pid.txt').write_text('111')
        for i in range(1,4):
            cycle = self.root/f'cycle-{i:02d}'
            cycle.mkdir()
            (cycle/'resume-pid.txt').write_text('111')
            for target in POINTS:
                touch(cycle,target,'111',Device(self.root/(target+'.png')))
        self.assertEqual(len(replay(self.root)['touches']),6)
        cycle = self.root/'cycle-01'
        for filename,content in [('pre-tap-home.png',(self.root/'settings.png').read_bytes()),
                                 ('pre-tap-home-after-pid.txt',b'222'),
                                 ('pre-tap-home-before-displays.txt',b'mCurrentFocus=Window{other/.Home}'),
                                 ('pre-tap-home.json',b'{}'),('resume-pid.txt',b'222')]:
            path = cycle/filename
            original = path.read_bytes()
            try:
                path.write_bytes(content)
                with self.subTest(filename=filename), self.assertRaises(ValueError): replay(self.root)
            finally:
                path.write_bytes(original)
        self.assertEqual(replay(self.root)['status'],'PASS')

    def test_audio_profile_back_and_cross_profile_denial(self):
        touch(self.root,'home','111',Device(self.root/'home.png'),settings_layout='audio-v1')
        device = Device(self.root/'settings_audio_v1.png')
        result = touch(self.root,'settings','111',device,system_back=True,settings_layout='audio-v1')
        self.assertEqual(result['settings_layout'],'audio-v1')
        self.assertEqual(result['method'],'KEYCODE_BACK')
        self.assertEqual(replay_system_back(self.root,'111',settings_layout='audio-v1')['settings'],result)
        with self.assertRaises(ValueError):
            replay_system_back(self.root,'111')
        for frame,profile in [('settings.png','audio-v1'),('settings_audio_v1.png','legacy')]:
            device = Device(self.root/frame)
            with self.assertRaises(ValueError):
                touch(self.root,'settings','111',device,system_back=True,settings_layout=profile)
            self.assertNotIn(('shell','input','keyevent','KEYCODE_BACK'),device.calls)
            self.assertFalse((self.root/'pre-tap-settings.json').exists())

    def test_audio_profile_six_receipts(self):
        (self.root/'launch-pid.txt').write_text('111')
        for i in range(1,4):
            cycle = self.root/f'cycle-{i:02d}'
            cycle.mkdir()
            (cycle/'resume-pid.txt').write_text('111')
            for target in POINTS:
                frame = 'settings_audio_v1' if target == 'settings' else target
                touch(cycle,target,'111',Device(self.root/(frame+'.png')),settings_layout='audio-v1')
        self.assertEqual(len(replay(self.root,settings_layout='audio-v1')['touches']),6)
        with self.assertRaises(ValueError):
            replay(self.root)


if __name__ == '__main__':
    unittest.main(verbosity=2)
