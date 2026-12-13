#!/usr/bin/env python3
"""Exercise the complete QA pipeline with simulated ADB and real PNG analysis.

These fixtures do not execute Android, Godot, or an actual APK. No device is
connected. The same harness and auditors used in CI process every capture.
"""
import hashlib
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

import android_active_battle_lifecycle as qa
import audit_android_active_battle as audit
from android_battle_failure_diagnostics import COMMANDS
from audit_android_battle_failure_diagnostics import audit as audit_failure
from check_android_battle_navigation import audit as audit_navigation
from check_android_menu_identity import TEMPLATES, unpack_mask
from test_android_active_battle_host import Clock, FakeDevice, reference
from test_audit_android_active_battle import pattern

SHA = 'a' * 40


def fixture_images(root):
    root.mkdir()
    images = {}
    for target in ('home', 'command', 'battle'):
        path = root / (target + '.png')
        pattern(path, target)
        if target in TEMPLATES:
            with Image.open(path) as original:
                image = original.copy()
            for _, box, color, size, encoded in TEMPLATES[target]:
                image.paste((10,20,32), box)
                mask = Image.new('L', size)
                for xy in unpack_mask(encoded, size):
                    mask.putpixel(xy, 255)
                mask = mask.resize((box[2]-box[0], box[3]-box[1]), Image.Resampling.NEAREST)
                image.paste((235,235,235) if color == 'white' else (240,195,40), box, mask)
            image.save(path)
        images[target] = path.read_bytes()
    path = root / 'black.png'
    Image.new('RGB', (2280,1080), 'black').save(path)
    images['black'] = path.read_bytes()
    return images


class PixelDevice(FakeDevice):
    """Only ADB is simulated; actual PNG bytes traverse the QA pipeline."""
    def __init__(self, ref, images, fault=None):
        super().__init__(ref, fault)
        self.images = images
        self.phase = 'not-running'
        self.command_captures = 0
        self.initial_black = True
        self.resumed = False

    def string(self, *args):
        before = self.screen
        result = super().string(*args)
        if args[:3] == ('shell','am','start'):
            self.phase = {'not-running':'launch','background':'battle-resumed','stopped':'cold-home'}[before]
            if before == 'background':
                self.resumed = True
        return result

    def adb(self, *args, timeout=30):
        if args == ('exec-out','screencap','-p'):
            self.commands.append(args)
            if self.initial_black:
                self.initial_black = False
                return self.images['black']
            if self.fault == 'black-resume' and self.resumed:
                return self.images['black']
            if self.screen == 'command':
                self.command_captures += 1
                # First capture is after opening the command screen; two
                # more are accepted samples. Fourth is the fresh save tap.
                if self.fault == 'wrong-save-image' and self.command_captures == 4:
                    return self.images.get('launch', self.images['home'])
            return self.images.get(self.phase, self.images[self.screen])
        if args[:3] == ('shell','input','tap'):
            # The actual game reuses End Turn and Continue coordinates.
            # Resolve the control against its expected stage, not a global
            # coordinate-to-name dictionary that loses aliases.
            control = {'launch':'home','battle-initial':'end_initial',
                       'battle-first':'menu_after_first','command':'resume' if qa.MANUAL in self.files else 'save',
                       'battle-resumed':'end_after_first','cold-home':'home_relaunch',
                       'battle-cold':'end_relaunch'}[self.phase]
            x,y = self.ref['points'][control]
            physical = qa.ANDROID_2D_MENU if control == 'menu_after_first' else (round(2280*x),round(1080*y))
            if args[3:5] != tuple(map(str,physical)):
                raise AssertionError('Unexpected coordinate for '+control)
            self.points[args[3:5]] = control
            result = super().adb(*args, timeout=timeout)
            self.phase = {'home':'battle-initial','end_initial':'battle-first',
                          'menu_after_first':'command','save':'command','resume':'battle-saved',
                          'end_after_first':'battle-second','home_relaunch':'battle-cold',
                          'end_relaunch':'battle-third'}[control]
            return result
        # Retain the genuine post-failure collector, but make unsupported
        # diagnostic commands explicitly unavailable in the simulated device.
        if args in COMMANDS.values() and timeout == 8:
            if args[:4] == ('exec-out','run-as',qa.PKG,'cat'):
                return super().adb(*args, timeout=timeout)
            if args == COMMANDS['pid.txt']:
                return self.pid.encode()
            if args == COMMANDS['logcat.txt']:
                return b'simulated diagnostic log'
            raise subprocess.CalledProcessError(1, args, stderr=b'not simulated')
        if args[:2] == ('logcat','-d') and timeout == 8:
            raise subprocess.CalledProcessError(1, args, stderr=b'not simulated')
        return super().adb(*args, timeout=timeout)


def prepare(root, ref):
    apk = root / 'apk'
    active = root / 'active'
    apk.mkdir()
    active.mkdir()
    package = apk / audit.APK
    package.write_bytes(b'host-only synthetic APK, never installed')
    (apk/'source_commit.txt').write_text(SHA+'\n')
    (apk/'main-source.sha256').write_text('host-only fixture manifest\n')
    (apk/'apk.sha256').write_text(audit.digest(package)+'  '+audit.APK+'\n')
    (apk/'battle-reference.json').write_text(json.dumps(ref))
    (apk/'battle-reference.sha256').write_text(audit.digest(apk/'battle-reference.json')+'  battle-reference.json\n')
    for path in apk.iterdir():
        if path != package:
            shutil.copyfile(path, active/path.name)
    return apk, active


class EndToEndHostTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.images = fixture_images(Path(temp.name)/'images')

    def exercise(self, mode, fault=None):
        ref = reference()
        ref['points']['home_relaunch'] = ref['points']['home'][:]
        for control in ('end_after_first','end_relaunch'):
            ref['points'][control] = ref['points']['end_initial'][:]
        device = PixelDevice(ref, self.images, fault)
        clock = Clock()
        with tempfile.TemporaryDirectory() as temp:
            apk, active = prepare(Path(temp), ref)
            out = active/'android'
            with patch.object(qa, 'adb', device.adb), patch.object(qa, 'string', device.string), \
                 patch.object(qa.time, 'monotonic', clock.monotonic), patch.object(qa.time, 'sleep', clock.sleep):
                if fault:
                    message = 'Surface did not recover: battle-resumed' if fault == 'black-resume' else 'Unexpected command header'
                    with self.assertRaisesRegex(ValueError, message):
                        qa.run(apk/audit.APK, active/'battle-reference.json', out, mode)
                else:
                    qa.run(apk/audit.APK, active/'battle-reference.json', out, mode)
            if fault:
                self.assertFalse((out/'active-battle-receipt.json').exists())
                result = audit_failure(out)
                self.assertFalse(result['certifies_recovery'])
                if fault == 'black-resume':
                    self.assertEqual(result['classification']['classification'], 'SAME_PID_BLACK_RESUME')
                    self.assertEqual(len(result['classification']['resume']['black_frames']), 25)
                    self.assertEqual(result['save_comparison']['auto']['status'], 'SAME_AS_LAST_OBSERVED')
                    self.assertEqual(result['save_comparison']['manual']['status'], 'SAME_AS_LAST_OBSERVED')
                else:
                    self.assertFalse((out/'save-tap.json').exists())
                    self.assertFalse(any(c[:3] == ('shell','input','tap') and device.points.get(c[3:5]) == 'save' for c in device.commands))
                return
            result = audit.audit(SHA, apk, active, mode)
            nav = audit_navigation(out)
            self.assertEqual(result['status'], 'PASS')
            self.assertEqual(len(result['checkpoints']), 6)
            self.assertEqual(result['taps'], 8)
            self.assertEqual(result['network']['offline_snapshots'], 48 if mode == 'offline' else 0)
            self.assertEqual(result['frames']['launch']['attempts'], {'ready':2,'rejected':1,'captures':3})
            self.assertEqual(len(nav['pre_taps']),4)
            self.assertFalse((out/'failure-diagnostics').exists())

    def test_normal_end_to_end(self): self.exercise('normal')
    def test_offline_end_to_end(self): self.exercise('offline')
    def test_black_resume_preserves_failure_and_saves(self): self.exercise('offline', 'black-resume')
    def test_wrong_image_prevents_save(self): self.exercise('normal', 'wrong-save-image')


if __name__ == '__main__':
    unittest.main(verbosity=2)
