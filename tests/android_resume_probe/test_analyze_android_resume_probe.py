import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from analyze_android_resume_probe import analyze, read_events


class ProbeFixtures(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for stage in ("launch", "resume"):
            (self.root / (stage + "-pid.txt")).write_text("42\n")

    def row(self, event, ticks, process, draw, redraw=0, pid=42):
        data = {"event": event, "ticks_ms": ticks, "process_frames": process,
                "post_draw_count": draw, "tree_paused": False, "root_visible": True,
                "scene": "res://scenes/Main.tscn", "redraw_count": redraw}
        return f"I/godot   ( {pid}): TARVOKA_RESUME_PROBE " + json.dumps(data)

    def events(self, *lines):
        (self.root / "resume-process-logcat.txt").write_text("\n".join(lines))

    def trace(self, status):
        data = {"stage": "resume", "status": status}
        if status == "PASS":
            content = b"fixture image"
            (self.root / "resume.png").write_bytes(content)
            data["samples"] = [{"status": "READY"}, {"status": "READY", "consecutive": 2,
                                "evidence": {"sha256": hashlib.sha256(content).hexdigest()}}]
        (self.root / "resume-readiness.json").write_text(json.dumps(data))

    def pair(self):
        return [self.row("resumed", 1, 0, 0), self.row("paused", 1000, 10, 8),
                self.row("resumed", 2000, 10, 8)]

    def test_missing_resume_log(self):
        self.assertEqual(analyze(self.root)["finding"], "NO_RESUME_LOG")

    def test_cold_resume_not_mistaken_for_pair(self):
        self.events(self.row("resumed", 1, 0, 0), self.row("heartbeat", 9000, 90, 80))
        self.assertEqual(analyze(self.root)["finding"], "NO_PAIRED_ENGINE_RESUME")

    def test_no_process_progress(self):
        self.events(*self.pair(), self.row("focus_in", 14000, 10, 8))
        self.assertEqual(analyze(self.root)["finding"], "NO_PROCESS_PROGRESS_OBSERVED")

    def test_process_progress_without_post_draw(self):
        self.events(*self.pair(), self.row("heartbeat", 14000, 100, 8))
        self.assertEqual(analyze(self.root)["finding"], "PROCESS_PROGRESS_WITHOUT_POST_DRAW")

    def test_draw_progress_does_not_certify_visual_recovery(self):
        self.events(*self.pair(), self.row("heartbeat", 14000, 100, 90),
                    self.row("redraw_requested", 32000, 200, 180, 13),
                    self.row("heartbeat", 40000, 250, 230))
        self.trace("FAIL")
        row = analyze(self.root)
        self.assertEqual(row["finding"], "PROCESS_AND_POST_DRAW_PROGRESS")
        self.assertEqual(row["visual_readiness"], "FAIL")
        self.assertEqual(row["intervention"]["post_draw_after"], 50)

    def test_readiness_hash_and_short_observation(self):
        self.events(*self.pair(), self.row("heartbeat", 8000, 30, 20))
        self.trace("PASS")
        self.assertEqual(analyze(self.root)["finding"], "SHORT_ENGINE_OBSERVATION")
        (self.root / "resume.png").write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "hash mismatch"):
            analyze(self.root)

    def test_wrong_pid_and_decreasing_counter(self):
        self.events(*self.pair(), self.row("heartbeat", 14000, 1, 8))
        with self.assertRaisesRegex(ValueError, "Nonmonotonic"):
            analyze(self.root)
        (self.root / "resume-pid.txt").write_text("43\n")
        with self.assertRaisesRegex(ValueError, "differs"):
            analyze(self.root)

    def test_wrong_pid_rows_ignored(self):
        self.assertEqual(read_events(self.row("ready", 1, 0, 0, pid=99), "42"), [])

    def test_premature_redraw_rejected(self):
        self.events(*self.pair(), self.row("redraw_requested", 5000, 20, 10, 5))
        with self.assertRaisesRegex(ValueError, "Premature"):
            analyze(self.root)


if __name__ == "__main__":
    unittest.main(verbosity=2)
