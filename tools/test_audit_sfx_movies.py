#!/usr/bin/env python3
"""Synthetic positive/negative integration cases for the media audit."""
import json
from pathlib import Path
import subprocess
import sys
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


    def test_strict_cli_and_log_identity(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            movie = root / "bomber_player_payload.mp4"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i",
                            "color=c=black:s=160x90:r=30:d=2", "-f", "lavfi", "-i",
                            "sine=f=440:r=48000:d=0.5", "-af", "adelay=500,apad",
                            "-t", "2", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                            "-c:a", "aac", str(movie)], check=True, timeout=30)
            (root / "bomber_ai_payload.mp4").write_bytes(movie.read_bytes())
            for action in ("player_payload", "ai_payload"):
                (root / ("bomber_" + action + ".log")).write_text(
                    'SFX_CAPTURE_EVENTS [{"cue":"explosion_light","frame":15}]\n'
                    'PASS native SFX capture: bomber ' + action + ' ["explosion_light"]\n')
            report = root / "report.json"
            command = [sys.executable, str(Path(__file__).with_name("audit_sfx_movies.py")),
                       str(root), "--contract", "a08-payload", "--output", str(report)]
            self.assertEqual(subprocess.run(command, capture_output=True, timeout=30).returncode, 0)
            result = json.loads(report.read_text())
            self.assertEqual(result["schema"], 2)
            self.assertEqual(result["failed"], 0)
            self.assertEqual(result["clip_count"], 2)
            self.assertTrue(all(len(r["log_sha256"]) == 64 for r in result["clips"]))
            log = root / "bomber_ai_payload.log"
            log.write_text(log.read_text().replace("bomber ai_payload", "bomber player_payload"))
            self.assertEqual(subprocess.run(command, capture_output=True, timeout=30).returncode, 1)
            result = json.loads(report.read_text())
            self.assertEqual(result["failed"], 1)
            self.assertTrue(any("role/action differs" in e for r in result["clips"] for e in r["errors"]))
            (root / "bomber_ai_payload.mp4").unlink()
            self.assertEqual(subprocess.run(command, capture_output=True, timeout=30).returncode, 1)
            result = json.loads(report.read_text())
            self.assertIn("missing native clips: bomber_ai_payload", result["inventory_errors"])


if __name__ == '__main__':
    unittest.main()
