"""Synthetic rejection tests plus deterministic adaptation of the real canonical test."""
import copy
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from verify_m03_android_tactical import verify_receipt,canonical_revision,SCOPE,FRAMES

class TacticalReceipt(unittest.TestCase):
    def setUp(self):
        self.sha="a"*64
        self.r=dict(schema=1,revision="1.39",runtime_os="Android",android_feature=True,
                    physical_phone=False,failures=0,scope=SCOPE,canonical_test_sha256=self.sha,
                    frames={n:"b"*64 for n in FRAMES},
                    observations=dict(fleet_m03_visible=11,fleet_m03_lod8=8,shared_hull_count=1,
                                      dead_omitted=True,fleet_read_only=True,water_move_valid=True,
                                      combat_valid=True,combat_read_only=True,
                                      fog=[dict(viewer=i,visible=1,lod8=1,hidden_omitted=True,read_only=True) for i in (0,1)],
                                      combat_units=[dict(id="attack",hp=12,cell=[3,2]),dict(id="target",hp=6,cell=[4,2])],
                                      fleet_sampled_colors=60,combat_sampled_colors=60))
    def verify(self):verify_receipt(self.r,self.sha)
    def test_valid(self):self.verify()
    def test_reject_revision_mismatch(self):
        self.r["revision"]="1.38"
        with self.assertRaisesRegex(ValueError,"runtime receipt"):self.verify()
    def test_explicit_older_revision(self):
        self.r["revision"]="1.38"
        verify_receipt(self.r,self.sha,"1.38")
        with self.assertRaisesRegex(ValueError,"runtime receipt"):
            verify_receipt(self.r,self.sha,"1.39")
    def test_reject_wrong_source(self):
        self.r["canonical_test_sha256"]="b"*64
        with self.assertRaisesRegex(ValueError,"scope/source"):self.verify()
    def test_reject_desktop(self):
        self.r["runtime_os"]="Linux"
        with self.assertRaisesRegex(ValueError,"runtime receipt"):self.verify()
    def test_reject_false_hardware(self):
        self.r["physical_phone"]=True
        with self.assertRaisesRegex(ValueError,"runtime receipt"):self.verify()
    def test_reject_unbounded_lod(self):
        self.r["observations"]["fleet_m03_lod8"]=11
        with self.assertRaisesRegex(ValueError,"fleet LOD"):self.verify()
    def test_reject_unshared_hull(self):
        self.r["observations"]["shared_hull_count"]=2
        with self.assertRaisesRegex(ValueError,"shared hull"):self.verify()
    def test_reject_hidden_enemy(self):
        self.r["observations"]["fog"][1]["hidden_omitted"]=False
        with self.assertRaisesRegex(ValueError,"fog viewers"):self.verify()
    def test_reject_state_mutation(self):
        self.r["observations"]["combat_read_only"]=False
        with self.assertRaisesRegex(ValueError,"read-only"):self.verify()
    def test_reject_wrong_move(self):
        self.r["observations"]["combat_units"][0]["cell"]=[2,0]
        with self.assertRaisesRegex(ValueError,"water move"):self.verify()
    def test_reject_no_damage(self):
        self.r["observations"]["combat_units"][1]["hp"]=12
        with self.assertRaisesRegex(ValueError,"combat damage"):self.verify()
    def test_reject_missing_frame(self):
        del self.r["frames"]["combat.png"]
        with self.assertRaisesRegex(ValueError,"frame inventory"):self.verify()

class CanonicalAdapter(unittest.TestCase):
    def test_unique_canonical_revision(self):
        with tempfile.TemporaryDirectory() as temp:
            path=Path(temp)/"canonical.gd"
            marker='check(model.get_meta("m03_art_revision","")=="1.38","actual authored model")'
            path.write_text(marker)
            self.assertEqual(canonical_revision(path),"1.38")
            for bad in ("",marker+"\n"+marker,marker.replace("1.38","invalid")):
                path.write_text(bad)
                with self.assertRaisesRegex(ValueError,"canonical model revision"):
                    canonical_revision(path)
    def test_preserve_canonical_assertions(self):
        root=Path(__file__).resolve().parent.parent
        path=root/"tests/test_m03_tactical_v1.gd"
        original=path.read_bytes()
        with tempfile.TemporaryDirectory() as temp:
            target=Path(temp)/"runner"
            subprocess.run([sys.executable,"-B",str(root/"tools/prepare_m03_android_tactical.py"),str(target)],cwd=root,check=True)
            result=(target/"runner.gd").read_text()
            self.assertIn(hashlib.sha256(original).hexdigest(),result)
            self.assertIn('"revision":"'+canonical_revision(path)+'"',result)
            self.assertNotIn('CANONICAL_REVISION',result)
            self.assertEqual(path.read_bytes(),original)
            for line in original.decode().splitlines():
                stripped=line.strip()
                if stripped.startswith("check(") and not any(x in stripped for x in ('image.save_png(', 'DirAccess.make_dir_recursive_absolute(folder)')):
                    self.assertIn(stripped,result)
            self.assertIn('check(DirAccess.dir_exists_absolute(folder),"battle capture directory exists")',result)
            self.assertEqual(result.count("DirAccess.make_dir_recursive_absolute(directory)"),1)
            self.assertNotIn("DirAccess.make_dir_recursive_absolute(folder)",result)
            self.assertIn('extends Node',result)
            self.assertNotIn('res://build/qa/m03-battle',result)
            self.assertIn('get_tree().quit(0 if failures==0 else 1)',result)

if __name__=="__main__":unittest.main()
