"""Exercise the pinned candidate producer and both replay gates with host fixtures.

Synthetic Android IO only. Never connect to ADB, install an APK, or claim
real Android execution. Imports the candidate's existing fixture machinery.
"""
import argparse
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

CANDIDATE = 'a39d334f05751d4851506e8470b582a8e8795e47'


def suite(candidate):
    sys.path.insert(0, str(Path(candidate).resolve() / 'tools/qa'))
    import android_pending_order_trial as trial
    import audit_android_pending_order as audit
    import android_nav_visible_guard as guard
    from test_android_pending_order_host import Device, Clock
    from test_android_pending_order_audit import reference
    from test_audit_android_active_battle import pattern
    from android_pending_back_action import SWIPE

    qa = trial.qa

    class EdgeDevice(Device):
        def __init__(self, ref, images, fault=None):
            super().__init__(ref)
            self.edge_fault = fault
            self.images = images
            self.sent = 0
            self.callback = False
            self.changed = False

        def string(self, *args):
            if args == ('shell','getprop','ro.build.version.sdk'):
                self.calls.append(args)
                return '36'
            if args == ('shell','settings','get','secure','navigation_mode'):
                self.calls.append(args)
                return '2'
            if args[:2] == ('logcat','-d') and '-b' not in args:
                self.calls.append(args)
                if self.callback:
                    pid = '222' if self.edge_fault == 'wrong_pid' else '111'
                    return f'I/TARVOKA_BACK_BRIDGE( {pid}): committed'
                return ''
            raw = super().string(*args)
            if args[:3] == ('shell','dumpsys','window'):
                hidden = self.edge_fault == 'hidden' and self.next_tap == 4
                top = 995 if self.edge_fault == 'occluded' else 1014
                raw += '\n' + guard.fixture(nav='false' if hidden else 'true',top=top)
                raw += 'mSystemGestureExclusion=SkRegion()\n'
                raw += 'InsetsSource type=systemGestures frame=[2198,0][2280,1080] visible=true sideHint=RIGHT\n'
            return raw

        def adb(self, *args, **kwargs):
            if args[:4] == ('shell','input','touchscreen','swipe'):
                self.calls.append(args)
                assert args[4:] == tuple(map(str,SWIPE)), 'Unexpected swipe'
                assert trial.POINTS[self.next_tap] == 'cancel_a'
                assert self.screen == 'battle' and self.pending == 'A'
                self.sent += 1
                self.next_tap += 1
                self.pending = None
                self.callback = self.edge_fault != 'missing_callback'
                self.changed = self.edge_fault != 'unchanged_frame'
                return b''
            if args == ('exec-out','screencap','-p'):
                self.calls.append(args)
                if self.changed:
                    self.changed = False
                    return self.images['changed']
                return self.images[self.screen]
            return super().adb(*args, **kwargs)

    class EdgeTests(unittest.TestCase):
        @classmethod
        def setUpClass(cls):
            cls.tmp = tempfile.TemporaryDirectory()
            cls.addClassCleanup(cls.tmp.cleanup)
            root = Path(cls.tmp.name)
            cls.images = {}
            for mode in ('home','battle'):
                image = root / (mode+'.png')
                pattern(image,mode)
                cls.images[mode] = image.read_bytes()
            # Make a genuine differing frame without changing its geometry.
            with Image.open(root/'battle.png') as im:
                image = im.convert('RGB')
                image.putpixel((500,500),(253,101,13))
                image.save(root/'changed.png')
            cls.images['changed'] = (root/'changed.png').read_bytes()
            assert cls.images['changed'] != cls.images['battle']

        def exercise(self, fault=None, error=None, sent=0, exact_sdk='36'):
            with tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                apk = root/'synthetic.apk'
                apk.write_bytes(b'host-only synthetic APK, not installable')
                ref = reference()
                # Use the actual historical vulnerable point for end turn.
                ref['points']['end_initial'] = [2106/2280,1004/1080]
                path = root/'reference.json'
                path.write_text(json.dumps(ref))
                out = root/'out'
                device = EdgeDevice(ref,self.images,fault)
                clock = Clock()
                with patch.object(qa,'adb',device.adb), patch.object(qa,'string',device.string), \
                     patch.object(trial.time,'monotonic',clock.monotonic),patch.object(trial.time,'sleep',clock.sleep):
                    if error:
                        # The actual frame recognizer is exercised in the
                        # complete positive path; use the preexisting fast
                        # frame fixture for early negative input boundaries.
                        with patch.object(qa,'await_frame',device.frame):
                            with self.assertRaisesRegex(ValueError,error):
                                trial.run(apk,path,out,cancel_with_back=True,edge=True,expected_sdk=exact_sdk)
                        self.assertFalse((out/'pending-order-receipt.json').exists())
                        self.assertEqual(device.sent,sent)
                        if fault in ('hidden','occluded'):
                            self.assertLessEqual(device.next_tap,4)
                        if fault in ('missing_callback','wrong_pid','unchanged_frame'):
                            self.assertEqual(device.next_tap,5)
                            self.assertFalse((out/'restage_a-tap.json').exists())
                    else:
                        trial.run(apk,path,out,cancel_with_back=True,edge=True,expected_sdk=exact_sdk)
                        self.assertEqual(device.sent,1)
                        self.assertEqual(device.next_tap,14)
                        self.assertEqual(device.launches,3)
                        result = audit.audit(apk,path,out,cancel_with_back=True,edge=True,
                                             require_trace=True,expected_sdk='36')
                        margin = guard.replay(out)
                        self.assertEqual(result['checkpoints'],15)
                        self.assertEqual(result['edge_callback_count'],1)
                        self.assertEqual(result['taps'],13)
                        self.assertEqual(result['predictive_progress_certified'],False)
                        self.assertEqual(margin['verified_phases'],42)
                        self.assertFalse(margin['full_ui_safe_area_certified'])
                        self.assertFalse(margin['production_approved'])
                        # Mutate actual archived input boundary, then require
                        # the independent guard to reject it even if its
                        # receipt still claims success.
                        target = out/'focus-tap-cancel_a-dispatch.json'
                        original = target.read_bytes()
                        sample = json.loads(original)
                        sample['windows'] = sample['windows'].replace(
                            'navigationBars frame=[0,1014][2280,1080] visible=true',
                            'navigationBars frame=[0,1014][2280,1080] visible=false')
                        self.assertNotEqual(sample,json.loads(original))
                        target.write_text(json.dumps(sample))
                        with self.assertRaisesRegex(ValueError,'visibility'):
                            guard.replay(out)
                        with self.assertRaisesRegex(ValueError,'Focus evidence digest'):
                            audit.audit(apk,path,out,cancel_with_back=True,edge=True,
                                        require_trace=True,expected_sdk='36')
                        target.write_bytes(original)
                        self.assertEqual(guard.replay(out),margin)
                self.assertNotIn(('shell','input','keyevent','KEYCODE_BACK'),device.calls)
                self.assertFalse(any(a[:3]==('shell','settings','put') for a in device.calls))
                self.assertFalse(any(a[:3]==('shell','pm','clear') or a[0]=='uninstall'
                                     for a in device.calls))

        def test_full_producer_to_two_replays(self):
            self.exercise()
        def test_hidden_navigation_stops_before_swipe(self):
            self.exercise('hidden','Unexpected navigationBars visibility')
        def test_occluded_end_turn_stops_before_tap(self):
            self.exercise('occluded','Action intersects visible system bar')
        def test_missing_callback_stops_before_restage(self):
            self.exercise('missing_callback','No unique original-process',sent=1)
        def test_wrong_pid_stops_before_restage(self):
            self.exercise('wrong_pid','No unique original-process',sent=1)
        def test_unchanged_frame_stops_before_restage(self):
            self.exercise('unchanged_frame','No visible state change',sent=1)
        def test_api33_edge_refused_before_any_io(self):
            self.exercise(error='exact API36 opt-in',exact_sdk='33')

    return unittest.defaultTestLoader.loadTestsFromTestCase(EdgeTests)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate',type=Path)
    args = p.parse_args()
    result = unittest.TextTestRunner(verbosity=2).run(suite(args.candidate))
    if not result.wasSuccessful():
        raise SystemExit(1)
    print(json.dumps({'scope':'host_fixture_only','candidate':CANDIDATE,
                      'tests':result.testsRun,'runtime_certified':False,
                      'hardware_certified':False,'production_approved':False}))
