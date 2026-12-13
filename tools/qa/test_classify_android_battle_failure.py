"""Synthetic archive controls, independent of the real archive replay."""
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from classify_android_battle_failure import PKG, classify, sha


STARTUP = '\n'.join([
    'V/Godot   ( 2510): OnCreate: GodotFragment{abc}',
    'V/Godot   ( 2510): OnDestroy: GodotFragment{abc}',
    'E/godot   ( 2510): USER ERROR: Condition "!_start_success" is true.',
    'V/Godot   ( 2510): OnCreate: GodotFragment{def}',
    'E/godot   ( 2510): USER ERROR: Instantiating a new ProjectSettings singleton is not supported.',
    'F/libc    ( 2510): Fatal signal 4 (SIGILL)',
    f'I/ActivityManager(  483): Process {PKG} (pid 2510) has died: fg TOP',
])


class FailureClassificationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.log = self.root/'final-logcat.txt'

    def test_startup_same_pid_recreation(self):
        self.log.write_text(STARTUP)
        result = classify(self.root)
        self.assertEqual(result['classification'], 'NATIVE_STARTUP_RECREATION_CRASH')
        self.assertEqual(result['startup']['pid'], '2510')
        self.assertFalse(result['startup']['controller_log_seen'])
        self.assertFalse(result['certifies_recovery'])

    def test_startup_require_order_and_same_pid(self):
        for text in (STARTUP.replace('GodotFragment{def}', 'GodotFragment{abc}'),
                     STARTUP.replace('!_start_success', 'different warning'),
                     STARTUP.replace('F/libc    ( 2510)', 'F/libc    ( 9999)'),
                     STARTUP.replace(PKG, 'com.other.app'),
                     '\n'.join(reversed(STARTUP.splitlines()))):
            with self.subTest(text=text):
                self.log.write_text(text)
                self.assertEqual(classify(self.root)['classification'], 'INCOMPLETE_OR_OTHER_FAILURE')

    def make_black(self):
        saved = self.root/'battle-saved.png'
        Image.new('RGB',(2280,1080),(20,40,60)).save(saved)
        (self.root/'battle-saved-trace.json').write_text(json.dumps([
            {'pid':'2510','status':'READY','evidence':{'sha256':sha(saved)}}]))
        rows = []
        for i in range(1,3):
            name = f'battle-resumed-attempt-{i:02d}.png'
            Image.new('RGB',(2280,1080),'black').save(self.root/name)
            rows.append({'pid':'2510','status':'REJECT','file':name})
        (self.root/'battle-resumed-trace.json').write_text(json.dumps(rows))

    def test_real_pixels_not_warning_define_black_resume(self):
        self.make_black()
        self.log.write_text('W/GLSurfaceView( 2510): EGL_BAD_SURFACE\nW/GLSurfaceView( 9999): !readyToDraw()')
        result = classify(self.root)
        self.assertEqual(result['classification'],'SAME_PID_BLACK_RESUME')
        self.assertEqual(len(result['resume']['black_frames']),2)
        self.assertTrue(result['resume']['egl_bad_surface_seen'])
        self.assertFalse(result['resume']['not_ready_to_draw_seen'])
        path = self.root/'battle-resumed-attempt-02.png'
        with Image.open(path) as original:
            image = original.copy()
        image.putpixel((0,0),(1,0,0))
        image.save(path)
        self.assertEqual(classify(self.root)['classification'],'INCOMPLETE_OR_OTHER_FAILURE')

    def test_black_reject_changed_pid_path_and_receipt(self):
        self.make_black()
        trace = self.root/'battle-resumed-trace.json'
        original = trace.read_text()
        for field,value in [('pid','9999'),('file','../outside.png'),('status','READY')]:
            rows = json.loads(original)
            rows[-1][field] = value
            trace.write_text(json.dumps(rows))
            self.assertEqual(classify(self.root)['classification'],'INCOMPLETE_OR_OTHER_FAILURE')
        trace.write_text(original)
        (self.root/'active-battle-receipt.json').write_text('{}')
        result = classify(self.root)
        self.assertEqual(result['classification'],'COMPLETION_RECEIPT_PRESENT_UNVERIFIED')
        self.assertFalse(result['certifies_recovery'])

    def test_missing_or_corrupt_capture_not_claimed(self):
        self.make_black()
        (self.root/'battle-resumed-attempt-02.png').write_bytes(b'not an image')
        self.assertEqual(classify(self.root)['classification'],'INCOMPLETE_OR_OTHER_FAILURE')


if __name__ == '__main__':
    unittest.main(verbosity=2)
