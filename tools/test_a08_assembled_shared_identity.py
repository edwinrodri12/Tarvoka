"""Exercise actual publisher provenance guards in isolated shell fixtures."""
import pathlib
import subprocess
import tempfile
import textwrap
import unittest

WORKFLOW = (pathlib.Path(__file__).resolve().parents[1] / ".github/workflows/tarvoka-3d-pages.yml").read_text()
P = "scripts/ui/UnitModels3D.gd"
A = "scripts/ui/BastionStudioAdapter.gd"
SRC = "/tmp/tarvoka-a08-shared-source.sha256"
OUT = "/tmp/tarvoka-a08-shared-assembled.sha256"


def guard(anchor):
    lines = WORKFLOW.splitlines()
    hits = [i for i, line in enumerate(lines) if line.strip() == anchor]
    assert len(hits) == 1, (anchor, hits)
    i = hits[0]
    start = next(j for j in range(i - 1, -1, -1)
                 if lines[j].lstrip().startswith(f"if [ -f {SRC} ]"))
    indent = lines[start][:-len(lines[start].lstrip())]
    end = next(j for j in range(i + 1, len(lines)) if lines[j] == indent + "fi")
    return textwrap.dedent("\n".join(lines[start:end + 1]))


INIT = f"sha256sum {P} {A} > {SRC}"
assert WORKFLOW.count(INIT) == 1
PRE = guard(f"sha256sum -c {SRC}")
CAP1 = guard(f"sha256sum {P} > {OUT}")
PRE2 = guard(f"grep -E '^[a-f0-9]{{64}}  scripts/ui/BastionStudioAdapter\\.gd$' {SRC} | sha256sum -c -")
CAP2 = guard(f"sha256sum {A} >> {OUT}")
FINAL = guard(f'test "$(wc -l < {OUT})" -eq 2')
assert (WORKFLOW.index(INIT) < WORKFLOW.index("sha256sum -c " + SRC)
        < WORKFLOW.index(f"sha256sum {P} > {OUT}")
        < WORKFLOW.index("scripts/ui/BastionStudioAdapter\\.gd
assert len({PRE, CAP1, PRE2, CAP2, FINAL}) == 5


class SharedIdentityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = pathlib.Path(self.tmp.name)
        (self.d / "scripts/ui").mkdir(parents=True)
        (self.d / "receipts").mkdir()
        self.put(P, "factory original")
        self.put(A, "_a08_production_requested:bool=true")
        self.runsh(INIT)

    def put(self, name, text):
        (self.d / name).write_text(text)

    def runsh(self, script, ok=True):
        script = script.replace(SRC, "receipts/source").replace(OUT, "receipts/assembled")
        result = subprocess.run(["bash", "-euo", "pipefail", "-c", script],
                                cwd=self.d, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)

    def stage1(self):
        self.runsh(PRE)
        self.put(P, "factory original + approved G09")
        self.runsh(CAP1)

    def stage2(self):
        self.runsh(PRE2)
        self.put(A, "_a08_production_requested:bool=true\nG09 approved defaults")
        self.runsh(CAP2)

    def ready(self):
        self.stage1()
        self.stage2()

    def test_expected_assembly(self):
        self.ready()
        self.runsh(FINAL)
        self.runsh(f"sha256sum -c {SRC}", False)

    def test_factory_changed_before(self):
        self.put(P, "unapproved")
        self.runsh(PRE, False)

    def test_adapter_changed_before(self):
        self.put(A, "unapproved")
        self.runsh(PRE, False)

    def test_adapter_changed_between(self):
        self.stage1()
        self.put(A, "unapproved")
        self.runsh(PRE2, False)

    def test_factory_changed_between(self):
        self.stage1()
        self.put(P, "unapproved")
        self.runsh(PRE2)
        self.runsh(CAP2, False)

    def test_factory_changed_after(self):
        self.ready()
        self.put(P, "unapproved")
        self.runsh(FINAL, False)

    def test_adapter_changed_after(self):
        self.ready()
        self.put(A, "unapproved")
        self.runsh(FINAL, False)

    def test_no_source(self):
        (self.d / "receipts/source").unlink()
        self.runsh(PRE, False)

    def test_no_assembled(self):
        self.stage1()
        (self.d / "receipts/assembled").unlink()
        self.runsh(CAP2, False)
        self.runsh(FINAL, False)

    def test_duplicate_assembled(self):
        self.ready()
        lines = (self.d / "receipts/assembled").read_text().splitlines()
        self.put("receipts/assembled", lines[0] + "\n" + lines[0] + "\n")
        self.runsh(FINAL, False)

    def test_empty_source(self):
        self.put("receipts/source", "")
        self.runsh(PRE, False)

    def test_legacy_without_a08_production(self):
        self.put(A, "legacy")
        (self.d / "receipts/source").unlink()
        self.runsh("\n".join([PRE, CAP1, PRE2, CAP2, FINAL]))
        self.assertFalse((self.d / "receipts/assembled").exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
 " + SRC)
        < WORKFLOW.index(f"sha256sum {A} >> {OUT}")
        < WORKFLOW.index(f'sha256sum -c {OUT}', WORKFLOW.index(f'sha256sum {A} >> {OUT}')))
assert len({PRE, CAP1, PRE2, CAP2, FINAL}) == 5


class SharedIdentityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = pathlib.Path(self.tmp.name)
        (self.d / "scripts/ui").mkdir(parents=True)
        (self.d / "receipts").mkdir()
        self.put(P, "factory original")
        self.put(A, "_a08_production_requested:bool=true")
        self.runsh(INIT)

    def put(self, name, text):
        (self.d / name).write_text(text)

    def runsh(self, script, ok=True):
        script = script.replace(SRC, "receipts/source").replace(OUT, "receipts/assembled")
        result = subprocess.run(["bash", "-euo", "pipefail", "-c", script],
                                cwd=self.d, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)

    def stage1(self):
        self.runsh(PRE)
        self.put(P, "factory original + approved G09")
        self.runsh(CAP1)

    def stage2(self):
        self.runsh(PRE2)
        self.put(A, "_a08_production_requested:bool=true\nG09 approved defaults")
        self.runsh(CAP2)

    def ready(self):
        self.stage1()
        self.stage2()

    def test_expected_assembly(self):
        self.ready()
        self.runsh(FINAL)
        self.runsh(f"sha256sum -c {SRC}", False)

    def test_factory_changed_before(self):
        self.put(P, "unapproved")
        self.runsh(PRE, False)

    def test_adapter_changed_before(self):
        self.put(A, "unapproved")
        self.runsh(PRE, False)

    def test_adapter_changed_between(self):
        self.stage1()
        self.put(A, "unapproved")
        self.runsh(PRE2, False)

    def test_factory_changed_between(self):
        self.stage1()
        self.put(P, "unapproved")
        self.runsh(PRE2)
        self.runsh(CAP2, False)

    def test_factory_changed_after(self):
        self.ready()
        self.put(P, "unapproved")
        self.runsh(FINAL, False)

    def test_adapter_changed_after(self):
        self.ready()
        self.put(A, "unapproved")
        self.runsh(FINAL, False)

    def test_no_source(self):
        (self.d / "receipts/source").unlink()
        self.runsh(PRE, False)

    def test_no_assembled(self):
        self.stage1()
        (self.d / "receipts/assembled").unlink()
        self.runsh(CAP2, False)
        self.runsh(FINAL, False)

    def test_duplicate_assembled(self):
        self.ready()
        lines = (self.d / "receipts/assembled").read_text().splitlines()
        self.put("receipts/assembled", lines[0] + "\n" + lines[0] + "\n")
        self.runsh(FINAL, False)

    def test_empty_source(self):
        self.put("receipts/source", "")
        self.runsh(PRE, False)

    def test_legacy_without_a08_production(self):
        self.put(A, "legacy")
        (self.d / "receipts/source").unlink()
        self.runsh("\n".join([PRE, CAP1, PRE2, CAP2, FINAL]))
        self.assertFalse((self.d / "receipts/assembled").exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
