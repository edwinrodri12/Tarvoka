"""Exercise exact embedded Studio overlay commands with a temporary fixture.
No Godot export or claim of real geometry validation is made here.
"""
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

WORKFLOW = (Path(__file__).resolve().parents[1]/'.github/workflows/tarvoka-3d-pages.yml').read_text()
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

    def test_actual_workflow_wiring(self):
        self.assertEqual(WORKFLOW.count(START),1)
        self.assertEqual(WORKFLOW.count(CHECK),2)
        self.assertEqual(WORKFLOW.count('      - "scripts/ui/InfantryGroundContact.gd"\n'),2)
        self.assertLess(WORKFLOW.index(START),WORKFLOW.index('      - name: Export native Godot 3D browser studio'))
        self.assertGreater(WORKFLOW.rindex(CHECK),WORKFLOW.index('      - name: Export native Godot 3D browser studio'))


if __name__=='__main__': unittest.main()
