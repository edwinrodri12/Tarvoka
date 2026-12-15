#!/usr/bin/env python3
"""Fail-closed helper fixtures plus optional immutable archive replay mutations."""
import argparse
import io
import json
from pathlib import Path
import sys
import unittest
import zipfile
from PIL import Image
import audit_android_startup_observations as audit

ARCHIVE_PATH = None


class StartupAudit(unittest.TestCase):
    def test_launch_time_identity(self):
        text = 'Status: ok\nLaunchState: COLD\nActivity: '+audit.COMPONENT+'\nTotalTime: 3936\nWaitTime: 3980\n'
        self.assertEqual(audit.launch_times(text, 'COLD')['android_total_ms'], 3936)
        for changed in (text+'TotalTime: 1\n', text.replace('3980','1'), text.replace('COLD','HOT'),
                        text.replace(audit.COMPONENT,'other/Activity'), text.replace('3936','-1')):
            with self.assertRaises(ValueError):
                audit.launch_times(changed, 'COLD')

    def test_log_order_and_process_identity(self):
        lines = ['Start proc 4180:'+audit.PKG+'/user', 'Displayed '+audit.COMPONENT+' for user 0: +3s936ms',
                 'V/Godot ( 4180): OnGodotSetupCompleted', 'V/Godot ( 4180): OnGodotMainLoopStarted']
        self.assertTrue(audit.phase_log(lines, '4180', 3936)['displayed_before_game_loop'])
        for changed in (lines[:1]+lines[2:], lines+lines[-1:], [lines[0],lines[2],lines[3],lines[1]],
                        [s.replace('4180','7380') for s in lines]):
            with self.assertRaises(ValueError):
                audit.phase_log(changed, '4180', 3936)

    def test_pixel_measurement_ignores_system_bar(self):
        image = Image.new('RGB', (2280,1080), (36,36,36))
        image.paste((0,0,0), (0,1014,2280,1080))
        out = io.BytesIO()
        image.save(out, format='PNG')
        result = audit.pixel_stats(out.getvalue())
        self.assertEqual(result['modal_rgb'], [36,36,36])
        self.assertEqual(result['modal_fraction'], 1)
        self.assertEqual(result['near_black_fraction'], 0)
        with self.assertRaises(ValueError):
            audit.pixel_stats(b'GIF89a'+b'\0'*20)

    def test_actual_archive_and_mutations(self):
        if ARCHIVE_PATH is None:
            self.skipTest('Pass --archive for real historical replay')
        raw = ARCHIVE_PATH.read_bytes()
        result = audit.audit(raw)
        self.assertEqual(result['sampled_rejections'], 10)
        self.assertIsNone(result['first_interactive_frame_ms'])
        self.assertFalse(result['production_approved'])
        with self.assertRaisesRegex(ValueError, 'SHA256'):
            audit.audit(raw+b'changed')
        for filename, mutate, message in (
            ('source_commit.txt', lambda b: b'0'*40, 'Source/tree'),
            ('android/initial-launch.txt', lambda b: b.replace(b'3936',b'3935'), 'Displayed time'),
            ('android/launch-trace.json', lambda b: mutate_json(b, lambda d: d[0].update(pid='999')), 'Invalid trace row'),
            ('android/launch-trace.json', lambda b: mutate_json(b, lambda d: d[0].update(capture_sha256='0'*64)), 'Capture digest'),
            ('android/final-logcat.txt', lambda b: b+b'\nchanged', 'Log digest'),
            ('android/launch-trace.json', lambda b: mutate_json(b, lambda d: d[-2].update(status='REJECT',reason='altered')), 'No confirmed final frame'),
        ):
            with self.subTest(filename=filename,message=message):
                out = io.BytesIO()
                with zipfile.ZipFile(io.BytesIO(raw)) as src, zipfile.ZipFile(out,'w') as dst:
                    for info in src.infolist():
                        data=src.read(info)
                        dst.writestr(info, mutate(data) if info.filename==filename else data)
                changed=out.getvalue()
                with self.assertRaisesRegex(ValueError,message):
                    audit.audit(changed,archive=audit.sha(changed))


def mutate_json(raw, modify):
    data=json.loads(raw)
    modify(data)
    return json.dumps(data).encode()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--archive',type=Path)
    a, rest=p.parse_known_args()
    ARCHIVE_PATH=a.archive
    unittest.main(argv=[sys.argv[0],*rest])
