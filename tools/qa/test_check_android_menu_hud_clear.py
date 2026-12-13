"""Reduced historical evidence and targeted negative fixtures, not renderer QA."""
import tempfile
import hashlib
import json
import unittest
from pathlib import Path
from PIL import Image
from check_android_menu_hud_clear import CLEAN, REGIONS, SIZE, VIEWPORT, accepted_samples, audit, check, compare, decode

# Actual overlapping HUD from artifacts 16593415225 (Home resume) and
# 16595495168 (Settings cycle-01). Only 4 x 12x8 RGB samples are retained.
DIRTY = {
    'home': 'eNqNke1P2lAUxv+DOVzsrW4uJkMgbIbYgvgG8mJX2ou36wuUVmxjrZRKeVUqukkyvyzLsu/7uD91l5BsicNC8ny4OeeX85znXHhlbFR7gLsEpRlaRV5YtpfFm9UkG6AV5XZxRm4OObMt2AOxcb2DDFyhYf2s92XKEOo9fqQF0759POuPv//6XTK8LaZacX3F9XGLqN69kv2/Y9/uwkLNCWeEJ17r+ih4H1Idab5NCM9mfyO20bBDHe6TERpEqJmatKIpEKFD67EAkdEkhhdh1qIUlT/5cMBGkrlYurhJH73bzuAuroSp7JSJ7RRSjLiV4fahmsjyiSyM7zGvY/SE2c4s6EVG5+9c5I+Cs5PxvRc5A8CrmQeciG++ZJsrqBv8F0DozmdQZ8rYDz/Y83654adFK3/q0cjM6y3G7G0cIMwAcYAZqfW5UG9fjn9Ce2iOvmmDx0pnrA2+xhl14iX0/p+f4E7fM+o/r1nMk52XGBuUg7KHoLd0bAHeeZ5x8BCi1Aj2IsqtBZnNQ75iVq2mdixLSFd4Vf6oSLtQSJVQURIxA6DLKJJ+Uev265ar5z6J1zdGo6Vrllo7VzEGTjyCc+Z7zWe8EOsEZw9x7h9V9QSG',
    'settings': 'eNqNkd1P2mAYxf+GXZVWMNMhNqipUBA3LRO0g7bQ0i/6IbaBVWiF1vJhNTpJ5s2yLF5vl/tT97ombjHQmpyLJ8/zS84571tqUQjvQdQ5VF8gmB3uSuq65sOFWoRWlGDLmkczSDso+o9gEO0rynQ5a8L3p3usATY40znzv4RMujMDQ4kzreuHs/H8+6/fdWO0Q7ZlJ5CcIGTW/suzus9U1UGa4F54revxme17Y1X2l3VHOFe7vdjGc4kMDmXyCwVOWAGDMvibFBohBC0AOJqB/zLIZj5faW4f1DKFI7R0vIF/fJcjwBVs0vlyyKB71SLJ7xDUB0bByjRWZrLvyRUUf2JyBPxar/jMJzQR1X0TZ9jDXVFONJyFDwiUYOxsu5sS3ei/SLQuU0Icw3khY93/qHXHjX5Q4nuV0xHOmhV9SJr+2wP2mRGGd9WOez5/ZKwr8+abNnmQvbk2+ZollWfmhTDqdItU/nm9IrN6M4CbF8u7O/TUr41siB4sY55OwizZsKK9oKaXZGIZFzAbh7Rstnu2diIKrC7RivhJEvYZrlhnjwU+ZEhJ0D+rl+NOz9GPWvx0ZvSHutZT1K4CsJCJ9UrFZma9nOFEdreT7s8/5o4IdA==',
}


class HudClearTests(unittest.TestCase):
    def test_clean_reference(self):
        for target in CLEAN:
            ref = decode(CLEAN[target])
            self.assertTrue(all(r['clear'] for r in compare(ref, ref).values()))

    def test_historical_overlap(self):
        for target in DIRTY:
            with self.subTest(target=target):
                result = compare(decode(DIRTY[target]), decode(CLEAN[target]))
                self.assertTrue(all(not row['clear'] for row in result.values()), result)

    def test_individual_indicator(self):
        for target in DIRTY:
            clean, dirty = decode(CLEAN[target]), decode(DIRTY[target])
            for name in REGIONS:
                with self.subTest(target=target, region=name):
                    actual = dict(clean, **{name: dirty[name]})
                    self.assertEqual([k for k,v in compare(actual, clean).items() if not v['clear']], [name])

    def test_audio_layout_historical_overlap_and_individual_indicators(self):
        clean, dirty = decode(CLEAN['settings_audio_v1']), decode(DIRTY['settings'])
        result = compare(dirty, clean)
        self.assertTrue(all(not row['clear'] for row in result.values()), result)
        for name in REGIONS:
            with self.subTest(region=name):
                actual = dict(clean, **{name: dirty[name]})
                self.assertEqual([k for k,v in compare(actual, clean).items() if not v['clear']], [name])

    def test_layouts_are_not_interchangeable(self):
        legacy, audio = decode(CLEAN['settings']), decode(CLEAN['settings_audio_v1'])
        for actual, expected in [(legacy,audio),(audio,legacy)]:
            self.assertTrue(any(not v['clear'] for v in compare(actual, expected).values()))
        with self.assertRaisesRegex(ValueError, 'Unknown Settings layout'):
            audit(Path('unused'), 'automatic')

    def test_small_rgb_variation(self):
        for target in CLEAN:
            clean = decode(CLEAN[target])
            actual = {k: bytes(min(255, v+3) for v in b) for k,b in clean.items()}
            self.assertTrue(all(r['clear'] for r in compare(actual, clean).values()))

    def test_wrong_geometry_or_format(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/'frame.png'
            Image.new('RGB', (1140,540)).save(path)
            with self.assertRaisesRegex(ValueError, 'viewport'):
                check(path, 'home')
            Image.new('RGB', VIEWPORT).save(path, format='JPEG')
            with self.assertRaisesRegex(ValueError, 'PNG'):
                check(path, 'home')

    def test_accepted_samples_and_tampering(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for stage, status, suffix in [('launch','READY','-readiness.json'), ('settings','MATCH','-trace.json')]:
                rows = []
                for i in range(1,3):
                    path = root/f'{stage}-attempt-{i:02d}.png'
                    path.write_bytes(f'sample-{i}'.encode())
                    rows.append({'file':path.name, 'status':status, 'consecutive':i,
                                 'evidence':{'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}})
                final = root/(stage+'.png')
                final.write_bytes((root/rows[-1]['file']).read_bytes())
                trace = {'stage':stage, 'status':'PASS', 'samples':rows}
                trace_path = root/(stage+suffix)
                trace_path.write_text(json.dumps(trace))
                self.assertEqual(len(accepted_samples(root,stage)),2)
                for key, value in [('file','../foreign.png'),('status','REJECT'),('consecutive',0)]:
                    old = rows[0][key]
                    rows[0][key] = value
                    trace_path.write_text(json.dumps(trace))
                    with self.assertRaises(ValueError):
                        accepted_samples(root,stage)
                    rows[0][key] = old
                trace_path.write_text(json.dumps(trace))
                final.write_bytes(b'wrong')
                with self.assertRaisesRegex(ValueError,'Final frame'):
                    accepted_samples(root,stage)
                final.write_bytes((root/rows[-1]['file']).read_bytes())
                (root/rows[0]['file']).write_bytes(b'altered')
                with self.assertRaisesRegex(ValueError,'SHA mismatch'):
                    accepted_samples(root,stage)

    def test_blank_and_solid(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/'frame.png'
            for target in CLEAN:
                for color in ['black','white',(21,35,48)]:
                    with self.subTest(target=target, color=color):
                        Image.new('RGB', VIEWPORT, color).save(path)
                        with self.assertRaises(ValueError):
                            check(path, target)


if __name__ == '__main__':
    unittest.main(verbosity=2)
