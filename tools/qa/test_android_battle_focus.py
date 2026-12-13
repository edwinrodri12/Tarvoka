"""Strict focus parser fixtures plus actual-shaped historical dump lines."""
import json
import tempfile
import unittest
from pathlib import Path

from android_battle_focus import validate, save, audit, manifest

PKG="com.edwinrodri12.tarvoka.playableqa"

def sample(pid="111"):
    return dict(pid=pid,activities=(
        "  topResumedActivity=ActivityRecord{f4b3f7 u0 "+PKG+"/com.godot.game.GodotApp} t9}\n"
        "  ResumedActivity: ActivityRecord{f4b3f7 u0 "+PKG+"/com.godot.game.GodotApp} t9}"),
        windows="  mCurrentFocus=Window{3910195 u0 "+PKG+"/com.godot.game.GodotApp}\n"
        "  mFocusedApp=ActivityRecord{f4b3f7 u0 "+PKG+"/com.godot.game.GodotApp} t9}")


class FocusTests(unittest.TestCase):
    def test_valid_positive_receipt(self):
        self.assertTrue(validate(sample(),"111",PKG))

    def test_pid_and_null_focus_fail(self):
        with self.assertRaisesRegex(ValueError,"process identity"): validate(sample("222"),"111",PKG)
        with self.assertRaisesRegex(ValueError,"not focused"):
            validate(dict(sample(),windows="mCurrentFocus=null"),"111",PKG)

    def test_dialog_classification(self):
        for pkg,expected in ((PKG,"TARVOKA_RUNTIME_FAILURE"),
                             ("com.google.android.apps.nexuslauncher","EMULATOR_INFRASTRUCTURE_FAILURE")):
            with self.assertRaisesRegex(ValueError,expected):
                validate(dict(sample(),windows="mCurrentFocus=Window{2 u0 Application Not Responding: "+pkg+"}"),"111",PKG)

    def test_ambiguous_focus_and_false_package(self):
        good=sample()
        for bad,error in ((dict(good,windows=good["windows"]+"\nmCurrentFocus=null"),"ambiguous"),
                          (dict(good,windows=good["windows"].replace(PKG,"other."+PKG)),"not focused"),
                          (dict(good,activities=good["activities"]+"\nResumedActivity: launcher/.Home"),"conflicting")):
            with self.assertRaisesRegex(ValueError,error): validate(bad,"111",PKG)

    def test_archive_rejects_consistent_tampered_hash(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);p=root/"focus-launch-accepted.json"
            save(p,sample(),"111",PKG)
            expected={p.name:"111"}
            recorded=manifest(root)
            self.assertEqual(audit(root,recorded,expected,PKG),1)
            p.write_text(json.dumps(sample("222")))
            with self.assertRaisesRegex(ValueError,"digest"): audit(root,recorded,expected,PKG)
            with self.assertRaisesRegex(ValueError,"Archived focus failed"): audit(root,manifest(root),expected,PKG)

    def test_inventory_and_failed_diagnostic(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);p=root/"focus-tap-home-before.json"
            with self.assertRaisesRegex(ValueError,"not focused"):
                save(p,dict(sample(),windows="mCurrentFocus=null"),"111",PKG)
            self.assertTrue(p.exists())
            with self.assertRaisesRegex(ValueError,"inventory"):
                audit(root,manifest(root),{},PKG)


if __name__=="__main__":
    unittest.main()
