import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from android_page_resume_probe import chronology,dwell_value,capture


def log(events):
    lines={'resume':'V/Godot   ( 1234): OnResume: fragment',
           'pause':'V/Godot   ( 1234): OnPause: fragment',
           'egl':'W/GLThread( 1234): eglSwapBuffers failed: EGL_BAD_SURFACE',
           'queue':'E/BufferQueueProducer( 1234): dequeueBuffer: BufferQueue has been abandoned',
           'sync':'E/SurfaceSyncGroup( 1234): Failed to receive transaction ready in 1000ms.',
           'other':'W/GLThread( 9876): eglSwapBuffers failed: EGL_BAD_SURFACE'}
    return '\n'.join(lines[x] for x in events)


class ProbeTests(unittest.TestCase):
    def test_before_and_after_resume_not_conflated(self):
        raw=log(['resume','sync','pause','other','queue','egl','resume','sync','egl'])
        row=chronology(raw,'1234')
        self.assertEqual(row['egl_counts'],{'before_pause':0,'paused':1,'after_resume':1})
        self.assertEqual(row['log_sha256'],hashlib.sha256(raw.encode()).hexdigest())
        self.assertEqual([x['kind'] for x in row['events']].count('surface_sync_timeout'),2)

    def test_reject_missing_or_extra_lifecycle(self):
        for events in (['resume','pause'],['resume','resume','pause','resume'],['pause','resume']):
            with self.assertRaises(ValueError):chronology(log(events),'1234')
        with self.assertRaises(ValueError):chronology(log(['resume','pause','resume']),'invalid')

    def test_dwell_opt_in(self):
        self.assertIsNone(dwell_value(None,experimental=False))
        for raw in ('3','15'):
            self.assertEqual(dwell_value(raw,experimental=True),int(raw))
            with self.assertRaises(ValueError):dwell_value(raw,experimental=False)
        for raw in ('0','300','3.0','-1',''):
            with self.assertRaises(ValueError):dwell_value(raw,experimental=True)

    def test_read_only_capture_and_error_receipt(self):
        with tempfile.TemporaryDirectory() as tmp:
            out=Path(tmp);calls=[]
            def query(*args):
                calls.append(args)
                if 'SurfaceFlinger' in args:raise RuntimeError('query failed')
                return 'read-only evidence'
            row=capture(out,'before_resume',query)
            self.assertEqual(row['layers']['status'],'ERROR')
            self.assertEqual(row['logcat']['sha256'],hashlib.sha256((out/'probe-before_resume-logcat.txt').read_bytes()).hexdigest())
            self.assertEqual(row,json.loads((out/'probe-before_resume.json').read_text()))
            self.assertEqual(len(calls),4)
            self.assertTrue(all(x[0]=='logcat' or x[:2]==('shell','dumpsys') for x in calls))
            with self.assertRaises(ValueError):capture(out,'invalid',query)


if __name__=='__main__':unittest.main()
