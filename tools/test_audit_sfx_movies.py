#!/usr/bin/env python3
"""Synthetic positive/negative integration cases for the media audit."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile
from audit_sfx_movies import audit, audit_zip


class MovieAudit(unittest.TestCase):
    def test_contract(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            movie = root / 'fixture.mp4'
            log = root / 'fixture.log'
            # Mono synthetic tone from 0.5 s to 1.0 s, padded to two seconds.
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i',
                            'color=c=black:s=160x90:r=30:d=2', '-f', 'lavfi', '-i',
                            'sine=f=440:r=48000:d=0.5', '-af', 'adelay=500,apad',
                            '-t', '2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
                            '-c:a', 'aac', str(movie)], check=True, timeout=30)

            def markers(frame, suffix=''):
                log.write_text('SFX_CAPTURE_EVENTS '+json.dumps([{'cue':'test','frame':frame}])+
                               '\nPASS native SFX capture: test test\n'+suffix)

            markers(15)
            self.assertEqual(audit(movie, log)['errors'], [])
            markers(40)
            errors = audit(movie, log)['errors']
            self.assertTrue(any('timing tolerance' in e for e in errors))
            self.assertTrue(any('no audible energy' in e for e in errors))
            markers(15, 'SCRIPT ERROR: synthetic failure\n')
            self.assertTrue(audit(movie, log)['errors'])
            markers(15)
            archive = root / 'fixture.zip'
            with zipfile.ZipFile(archive, 'w') as z:
                z.write(movie, movie.name)
            with self.assertRaisesRegex(ValueError, 'missing paired'):
                audit_zip(archive)
            with zipfile.ZipFile(archive, 'a') as z:
                z.write(log, log.name)
            self.assertEqual(audit_zip(archive)[0]['errors'], [])
            silent = root / 'silent.mp4'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(movie),
                            '-af', 'volume=0', '-c:v', 'copy', str(silent)],
                           check=True, timeout=30)
            self.assertIn('silent track', audit(silent, log)['errors'])
            loud = root / 'loud.mp4'
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(movie),
                            '-af', 'volume=30', '-c:v', 'copy', str(loud)],
                           check=True, timeout=30)
            self.assertIn('decoded samples at or above full scale', audit(loud, log)['errors'])


if __name__ == '__main__':
    unittest.main()
