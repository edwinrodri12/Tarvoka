"""Archive-only synthetic controls for context and save evidence."""
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

from audit_android_resume_context import audit, bind_apk_archive, canonical, digest_line
from analyze_android_resume_archive import sha
import test_analyze_android_resume_archive as fixtures


class ResumeContextTests(unittest.TestCase):
    def case(self, black=False, mutate=None):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "base.zip"
            fixture = fixtures.ResumeArchiveTests()
            fixture.fixture(path, black)
            with zipfile.ZipFile(path) as z:
                entries = {n: z.read(n) for n in z.namelist()}
            raw = fixture.png(False)
            state = {"units": [], "faction": 0}
            reference = canonical({"after_first": state})
            prefix = "android/"
            rows = [dict(pid="123", status="READY", evidence={"sha256": sha(raw)})] * 2
            entries.update({"apk.sha256": "a" * 64 + "  TARVOKA-playable-emulator-qa.apk\n",
                            "source_commit.txt": "b" * 40 + "\n", "battle-reference.json": reference,
                            "battle-reference.sha256": sha(reference) + "  battle-reference.json\n",
                            prefix + "battle-saved.png": raw,
                            prefix + "battle-saved-trace.json": json.dumps(rows),
                            prefix + "home-tap.json": '{"pid":"123"}',
                            prefix + "first-auto.json": canonical(state),
                            prefix + "first-manual.json": canonical(state)})
            if not black:
                for n in ("resume-auto.json", "resume-manual.json"):
                    entries[prefix + n] = canonical(state)
            if mutate:
                mutate(entries)
            with zipfile.ZipFile(path, "w") as z:
                for n, raw in entries.items():
                    z.writestr(n, raw)
            return audit(path)

    def test_success(self):
        row = self.case()
        self.assertTrue(row["post_resume_frame_equal"])
        self.assertEqual(row["post_resume_saves_verified"], 2)
        self.assertEqual(row["declared_apk_sha256"], "a" * 64)

    def test_failure_does_not_claim_save_loss(self):
        row = self.case(black=True)
        self.assertIsNone(row["post_resume_frame_equal"])
        self.assertEqual(row["post_resume_saves_verified"], 0)
        self.assertEqual(row["post_resume_saves_expected"], 2)

    def test_wrong_digest(self):
        with self.assertRaisesRegex(ValueError, "Reference digest mismatch"):
            self.case(mutate=lambda e: e.update({"battle-reference.sha256": "0" * 64 + "  battle-reference.json\n"}))

    def test_wrong_save(self):
        for n in ("first-auto.json", "resume-manual.json"):
            with self.subTest(n=n), self.assertRaisesRegex(ValueError, "save differs"):
                self.case(mutate=lambda e: e.update({"android/" + n: b"{}"}))

    def test_missing_checkpoint(self):
        with self.assertRaisesRegex(ValueError, "lacks expected save"):
            self.case(mutate=lambda e: e.pop("android/resume-auto.json"))

    def test_wrong_tap_pid(self):
        with self.assertRaisesRegex(ValueError, "Home tap PID"):
            self.case(mutate=lambda e: e.update({"android/home-tap.json": '{"pid":"456"}'}))

    def test_wrong_pre_frame(self):
        with self.assertRaisesRegex(ValueError, "final frame mismatch"):
            self.case(mutate=lambda e: e.update({"android/battle-saved.png": fixtures.ResumeArchiveTests().png(True)}))

    def test_digest_filename(self):
        with self.assertRaisesRegex(ValueError, "Invalid digest declaration"):
            digest_line(b"a" * 64 + b"  another.apk", "expected.apk")

    def test_bind_independent_signed_archive(self):
        from test_audit_qa_apk_signatures import SignatureTests
        SignatureTests.setUpClass()
        raw = SignatureTests().fixture()
        for stage, refname in (("battle-resumed", "battle-reference.json"),
                               ("battle-resumed-pending", "pending-reference.json")):
            with self.subTest(stage=stage), tempfile.TemporaryDirectory() as temp:
                path = Path(temp) / "apk.zip"
                reference = b'{"test":true}'
                result = dict(stage=stage, declared_apk_sha256=sha(raw), source_commit="b" * 40,
                              reference_sha256=sha(reference))
                with zipfile.ZipFile(path, "w") as z:
                    z.writestr("TARVOKA-playable-emulator-qa.apk", raw)
                    z.writestr("apk.sha256", sha(raw) + "  TARVOKA-playable-emulator-qa.apk\n")
                    z.writestr("source_commit.txt", "b" * 40 + "\n")
                    z.writestr(refname, reference)
                    z.writestr(refname.replace(".json", ".sha256"), sha(reference) + "  " + refname + "\n")
                self.assertTrue(bind_apk_archive(result, path)["apk_archive_context_verified"])
                for key, error in (("declared_apk_sha256", "digest mismatch"),
                                   ("source_commit", "source mismatch"),
                                   ("reference_sha256", "reference mismatch")):
                    with self.subTest(key=key), self.assertRaisesRegex(ValueError, error):
                        bind_apk_archive(dict(result, **{key: "wrong"}), path)


if __name__ == "__main__":
    unittest.main()
