"""Exercise exact embedded Studio overlay commands with a temporary fixture.
No Godot export or claim of real geometry validation is made here.
"""
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

WORKFLOW = (Path(__file__).resolve().parents[1]/'.github/workflows/tarvoka-3d-pages.yml').read_text()
# The step after the export left the workflow for a script of its own (e27135dd2).
IDENTITY = (Path(__file__).resolve().parents[1]/'.github/scripts/tarvoka-studio-identity.sh').read_text()
START = "          # BattleTerrain3D now calls the shared infantry contact solver."
END = "          # Keep the M01 live-battle dependency in the same snapshot as the"
CHECK = """          if grep -Fq 'res://scripts/ui/InfantryGroundContact.gd' scripts/ui/BattleTerrain3D.gd; then
            test -s /tmp/tarvoka-infantry-ground-contact.sha256
            sha256sum -c /tmp/tarvoka-infantry-ground-contact.sha256
          fi
"""
RECEIPT = '/tmp/tarvoka-infantry-ground-contact.sha256'
COPY = textwrap.dedent(WORKFLOW[WORKFLOW.index(START):WORKFLOW.index(END)]).replace(RECEIPT,'contact.sha256')
VERIFY = textwrap.dedent(CHECK).replace(RECEIPT,'contact.sha256')


class GroundContactOverlayTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.ui = self.root/'scripts/ui'
        self.src = self.root/'hq-android-v15/scripts/ui'
        self.ui.mkdir(parents=True)
        self.src.mkdir(parents=True)
        self.target = self.ui/'InfantryGroundContact.gd'
        self.original = self.src/self.target.name
        self.terrain = self.ui/'BattleTerrain3D.gd'
        self.target.write_bytes(b'old checkout')
        self.terrain.write_text('extends RefCounted\nconst C=preload("res://scripts/ui/InfantryGroundContact.gd")\n')

    def tearDown(self):
        self.temp.cleanup()

    def bash(self, script):
        return subprocess.run(['bash','-euo','pipefail','-c',script],cwd=self.root,capture_output=True)

    def test_exact_copy_and_verification(self):
        self.original.write_bytes(b'exact source from reviewed checkout')
        self.assertEqual(self.bash(COPY).returncode,0)
        self.assertEqual(self.original.read_bytes(),self.target.read_bytes())
        self.assertEqual(self.bash(VERIFY).returncode,0)

    def test_legacy_without_dependency(self):
        self.terrain.write_text('extends RefCounted\n')
        self.assertEqual(self.bash(COPY).returncode,0)
        self.assertEqual(self.target.read_bytes(),b'old checkout')
        self.assertFalse((self.root/'contact.sha256').exists())
        self.assertEqual(self.bash(VERIFY).returncode,0)

    def test_missing_and_empty_fail_closed(self):
        self.assertNotEqual(self.bash(COPY).returncode,0)
        self.original.write_bytes(b'')
        self.assertNotEqual(self.bash(COPY).returncode,0)
        self.assertEqual(self.target.read_bytes(),b'old checkout')

    def test_detect_mutation_and_missing_receipt(self):
        self.original.write_bytes(b'exact source')
        self.assertEqual(self.bash(COPY).returncode,0)
        self.target.write_bytes(b'changed source')
        self.assertNotEqual(self.bash(VERIFY).returncode,0)
        self.target.write_bytes(b'exact source')
        (self.root/'contact.sha256').unlink()
        self.assertNotEqual(self.bash(VERIFY).returncode,0)

    def test_combined_optional_infantry_dependency_closure(self):
        start = "          # Keep optional infantry dependencies byte-exact"
        end = "          # A08 must come from the identical source"
        self.assertEqual(WORKFLOW.count(start), 1)
        closure = textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])
        edges = (
            ("BattleTerrain3D.gd", "InfantryGroundContact.gd"),
            ("BattleTerrain3D.gd", "InfantryGuardLod8Review.gd"),
            ("BattleTerrain3D.gd", "InfantryGuardGripReview.gd"),
            ("UnitModels3D.gd", "InfantryGuardGripReview.gd"),
            ("BastionStudioAdapter.gd", "InfantryGuardGripReview.gd"),
            ("BastionStudioAdapter.gd", "InfantryGuardLod8Review.gd"),
            ("Battle3DMapView.gd", "InfantryEngineerBattleIndexController.gd"),
            ("InfantryEngineerBattleIndexController.gd", "InfantryEngineerLod8IndexReview.gd"),
        )
        # Populate the authoritative checkout before copying any transitive caller.
        for caller, dependency in edges:
            path = self.src/caller
            with path.open("a") as f:
                f.write('preload("res://scripts/ui/'+dependency+'")\n')
            if not (self.src/dependency).exists():
                (self.src/dependency).write_text("source:"+dependency)
        callers = {caller for caller, _ in edges}
        for caller in callers:
            if caller != "InfantryEngineerBattleIndexController.gd":
                (self.ui/caller).write_bytes((self.src/caller).read_bytes())
        for _, dependency in edges:
            (self.ui/dependency).write_text("stale:"+dependency)
        result = self.bash(closure+"\n"+COPY)
        self.assertEqual(result.returncode, 0, result.stderr)
        for _, dependency in edges:
            with self.subTest(dependency=dependency):
                self.assertEqual((self.ui/dependency).read_bytes(), (self.src/dependency).read_bytes())
        self.assertEqual(self.bash(VERIFY).returncode, 0)
        # A missing transitive source must stop the export, not leave stale data.
        (self.src/"InfantryEngineerLod8IndexReview.gd").unlink()
        self.assertNotEqual(self.bash(closure).returncode, 0)

    def test_actual_workflow_wiring(self):
        self.assertEqual(WORKFLOW.count(START),1)
        self.assertEqual(WORKFLOW.count(CHECK),1)
        self.assertEqual(IDENTITY.count(textwrap.dedent(CHECK)),1)
        self.assertEqual(WORKFLOW.count('      - "scripts/ui/InfantryGroundContact.gd"\n'),2)
        self.assertLess(WORKFLOW.index(START),WORKFLOW.index('      - name: Export native Godot 3D browser studio'))
        self.assertGreater(WORKFLOW.index('          script=.github/workflow-source/.github/scripts/tarvoka-studio-identity.sh\n'),WORKFLOW.index('      - name: Export native Godot 3D browser studio'))


if __name__=='__main__': unittest.main()
