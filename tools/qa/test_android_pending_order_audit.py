"""Synthetic pending-order archive fixtures, not an Android execution."""
import copy
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import android_pending_order_trial as trial
import audit_android_pending_order as audit
from test_audit_android_active_battle import pattern
from test_android_battle_focus import sample as focus_sample
import android_battle_focus as focus_proof
from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction


def write(path,value):
    path.write_text(json.dumps(value))


def reference():
    before=dict(version=1,faction=0,winner=-1,terrain=[[0]],
                units=[dict(id="A",pos=[1,2]),dict(id="B",pos=[1,5]),
                       dict(id="X",pos=[5,2]),dict(id="Y",pos=[5,5])])
    a=copy.deepcopy(before); a["units"][0].update(pos=[2,2],moved=True)
    b=copy.deepcopy(a); b["units"][1].update(pos=[2,5],moved=True)
    points={name:[.5,.5] for name in trial.POINTS}
    for name,(x,y) in trial.ANCHORS.items(): points[name]=[x/2280,y/1080]
    return dict(schema=1,canvas=[1520,720],physical=[2280,1080],
                points=points,baseline=before,after_a=a,after_b=b)


class AuditFixtures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.template=Path(cls.tmp.name)/"template"
        cls.template.mkdir()
        root=cls.template/"android";root.mkdir()
        apk=cls.template/"test.apk";apk.write_bytes(b"synthetic APK fixture")
        ref=reference();path=cls.template/"reference.json";write(path,ref)
        states={}
        for name in trial.STATES:
            f=root/(name+".json");write(f,ref[name]);states[name]=audit.digest(f)
        checks={}
        for name,state in audit.CHECKPOINTS.items():
            shutil.copyfile(root/(state+".json"),root/(name+".json"))
            checks[name]=states[state]
            (root/(name+"-files.txt")).write_text(trial.qa.AUTO+"\n")
        write(root/"startup-preflight.json",dict(broadcast_idle="All broadcast queues are idle!",
              samples=[dict(boot_completed="1",bootanim="stopped",game_pid="",windows="mCurrentFocus=Window{ launcher/.Home}") for _ in range(3)]))
        for stage,pid in (("initial","111"),("resume","111"),("cold","333")):
            (root/(stage+"-launch.txt")).write_text("Status: ok\n")
            (root/(stage+"-pid.txt")).write_text(pid+"\n")
        receipt=dict(schema=4,status="PASS",physical_phone=False,manual_slot_absent=True,
                   startup_sha256=audit.digest(root/"startup-preflight.json"),
                   original_pid="111",cold_pid="333",apk_sha256=audit.digest(apk),
                   reference_sha256=audit.digest(path),states=states,checkpoints=checks,taps=len(trial.POINTS))
        write(root/"device.json",dict(qemu=["1","0"],abis="x86_64,x86",sdk="33",initial_packages=""))
        for name,value in {"install.txt":"Success","background-activities.txt":"mResumedActivity: launcher/.Home",
                           "events.txt":"","final-logcat.txt":""}.items():
            (root/name).write_text(value)
        for mode in ("home","battle"): pattern(cls.template/(mode+".png"),mode)
        for stage,(previous,changed) in audit.STAGES.items():
            mode="home" if stage in ("launch","cold-home") else "battle"
            dest=root/(stage+".png");shutil.copyfile(cls.template/(mode+".png"),dest)
            rows=[]
            pid="333" if stage in audit.COLD_STAGES else "111"
            write(root/f"focus-{stage}-accepted.json",focus_sample(pid))
            for i in (1,2):
                write(root/f"focus-{stage}-attempt-{i:02d}.json",focus_sample(pid))
                name=f"{stage}-attempt-{i:02d}.png";shutil.copyfile(dest,root/name)
                rows.append(dict(file=name,pid="333" if stage in audit.COLD_STAGES else "111",
                                 status="READY",surface=trial.qa.surface_evidence(dest),evidence=inspect(dest),
                                 delta=difference_fraction(root/(previous+".png"),dest) if previous else None))
            write(root/(stage+"-trace.json"),rows)
        for name,point in ref["points"].items():
            write(root/(name+"-tap.json"),dict(name=name,physical=[round(2280*point[0]),round(1080*point[1])],
                  pid="333" if name in audit.COLD_TAPS else "111"))
            for suffix in ("before","after"):
                shutil.copyfile(cls.template/"home.png",root/f"{name}-{suffix}.png")
                write(root/f"focus-tap-{name}-{suffix}.json",focus_sample("333" if name in audit.COLD_TAPS else "111"))
        receipt["focus"]=focus_proof.manifest(root)
        write(root/"pending-order-receipt.json",receipt)

    def case(self,mutate=None,error=None,*,cancel_with_back=False):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/"copy";shutil.copytree(self.template,p);root=p/"android"
            if mutate: mutate(p,root)
            if error:
                with self.assertRaisesRegex(ValueError,error):
                    audit.audit(p/"test.apk",p/"reference.json",root,cancel_with_back=cancel_with_back)
            else:
                result=audit.audit(p/"test.apk",p/"reference.json",root,cancel_with_back=cancel_with_back)
                self.assertEqual(result["checkpoints"],15)
                self.assertEqual(result["taps"],13 if cancel_with_back else 14)
                if cancel_with_back:
                    self.assertEqual(result["back_events"],1)
                    self.assertEqual(result["cancel_method"],"KEYCODE_BACK")
                self.assertEqual(len(result["frames"]),12)
                self.assertEqual(result["focus_samples"],79 if cancel_with_back else 64+int((root/"focus-final.json").exists()))

    def test_valid_archive(self): self.case()
    def test_legacy_trace_cannot_certify_new_run(self):
        def mutate(a,r):
            with self.assertRaisesRegex(ValueError,"Trace capture digest mismatch"):
                audit.audit(a/"test.apk",a/"reference.json",r,require_trace=True)
        self.case(mutate)
    @staticmethod
    def terminal_receipts(p,r):
        q=r/"pending-order-receipt.json";receipt=json.loads(q.read_text())
        (r/"launcher.txt").write_text(trial.qa.PKG+"/com.godot.game.GodotApp\n")
        (r/"background-pid.txt").write_text("111\n")
        (r/"stopped-pid.txt").write_text("")
        (r/"stopped-pid-status.txt").write_text("1")
        (r/"stopped-pid-stderr.txt").write_text("")
        receipt["stop_evidence"]=trial.qa.validate_stopped(r)
        receipt["terminal_evidence"]=trial.back_action.terminal_receipt(r)
        write(r/"focus-final.json",focus_sample("333"))
        receipt["focus"]=focus_proof.manifest(r);write(q,receipt)
    @staticmethod
    def back_receipts(p,r):
        AuditFixtures.terminal_receipts(p,r)
        q=r/"pending-order-receipt.json";receipt=json.loads(q.read_text())
        receipt.update(trial.back_action.contract(len(trial.POINTS),True))
        ref=json.loads((p/"reference.json").read_text())
        for name,point in ref["points"].items():
            action=trial.back_action.action_record(name,point,"333" if name in audit.COLD_TAPS else "111",True)
            action["captures"]=trial.back_action.capture_receipt(r,name)
            write(r/(name+"-tap.json"),action)
            shutil.copyfile(r/f"focus-tap-{name}-before.json",r/f"focus-tap-{name}-dispatch.json")
        receipt["focus"]=focus_proof.manifest(r);write(q,receipt)
    def test_touch_terminal_archive(self):
        self.case(self.terminal_receipts)
    def test_touch_terminal_final_focus_mutations(self):
        for missing in (True,False):
            def mutate(p,r):
                self.terminal_receipts(p,r)
                f=r/"focus-final.json"
                if missing: f.unlink()
                else: write(f,focus_sample("111"))
                q=r/"pending-order-receipt.json";receipt=json.loads(q.read_text())
                receipt["focus"]=focus_proof.manifest(r);write(q,receipt)
            with self.subTest(missing=missing):
                self.case(mutate,"Focus receipt inventory mismatch" if missing else "Archived focus failed")
    def test_valid_native_back_archive(self):
        self.case(self.back_receipts,cancel_with_back=True)
    def test_legacy_archive_cannot_certify_native_back(self):
        self.case(error="cancellation mode or action count mismatch",cancel_with_back=True)
    def test_native_back_archive_requires_explicit_audit_mode(self):
        self.case(self.back_receipts,"cancellation mode or action count mismatch")
    def test_native_back_tap_substitution_refused(self):
        def mutate(p,r):
            self.back_receipts(p,r)
            ref=json.loads((p/"reference.json").read_text())
            write(r/"cancel_a-tap.json",trial.back_action.action_record("cancel_a",ref["points"]["cancel_a"],"111"))
        self.case(mutate,"Tap evidence mismatch",cancel_with_back=True)
    def test_native_back_capture_substitution_refused(self):
        def mutate(p,r):
            self.back_receipts(p,r)
            shutil.copyfile(p/"battle.png",r/"cancel_a-after.png")
        self.case(mutate,"Tap evidence mismatch",cancel_with_back=True)
    def test_native_back_capture_missing_digest_refused(self):
        def mutate(p,r):
            self.back_receipts(p,r)
            f=r/"confirm_b-tap.json";v=json.loads(f.read_text());v.pop("captures");write(f,v)
        self.case(mutate,"Tap evidence mismatch",cancel_with_back=True)
    def test_native_back_terminal_evidence_mutations(self):
        for name,value,error in (("background-pid.txt","999","Background PID mismatch"),
                                 ("stopped-pid.txt","111","Force-stop absence not confirmed"),
                                 ("stopped-pid-status.txt","0","Force-stop absence not confirmed"),
                                 ("stopped-pid-stderr.txt","error: device offline","Force-stop absence not confirmed"),
                                 ("background-activities.txt","","foreign background activity"),
                                 ("final-logcat.txt","SCRIPT ERROR: fixture","Runtime error recorded")):
            def mutate(p,r):
                self.back_receipts(p,r);(r/name).write_text(value)
                q=r/"pending-order-receipt.json";receipt=json.loads(q.read_text())
                receipt["terminal_evidence"]=trial.back_action.terminal_receipt(r);write(q,receipt)
            with self.subTest(name=name):
                self.case(mutate,error,cancel_with_back=True)
    def test_native_back_terminal_digest_mismatch(self):
        def mutate(p,r):
            self.back_receipts(p,r);(r/"final-logcat.txt").write_text("changed")
        self.case(mutate,"Terminal evidence digest mismatch",cancel_with_back=True)
    def test_native_back_dispatch_activity_mutation(self):
        def mutate(p,r):
            self.back_receipts(p,r)
            sample=focus_sample("111")
            for key in ("activities","windows"):
                sample[key]=sample[key].replace("com.godot.game.GodotApp","OtherActivity")
            write(r/"focus-tap-cancel_a-dispatch.json",sample)
            q=r/"pending-order-receipt.json";receipt=json.loads(q.read_text())
            receipt["focus"]=focus_proof.manifest(r);write(q,receipt)
        self.case(mutate,"foreground activity changed",cancel_with_back=True)
    def test_preview_mutation(self):
        self.case(lambda p,r:shutil.copyfile(r/"after_a.json",r/"preview-a.json"),"Uncommitted order")
    def test_cold_pending_leak(self):
        self.case(lambda p,r:shutil.copyfile(r/"after_b.json",r/"cold-unselected-destination.json"),"Uncommitted order")
    def test_manual_created(self):
        self.case(lambda p,r:(r/"selected-a-files.txt").write_text(trial.qa.AUTO+"\n"+trial.qa.MANUAL),"Unexpected manual")
    def test_missing_auto_listing(self):
        self.case(lambda p,r:(r/"selected-a-files.txt").write_text("ls: failed"),"Missing autosave")
    def test_same_pid(self):
        def mutate(p,r):
            f=r/"pending-order-receipt.json";v=json.loads(f.read_text());v["cold_pid"]="111";write(f,v)
        self.case(mutate,"Invalid process transition")
    def test_wrong_tap(self):
        def mutate(p,r):
            f=r/"confirm_b-tap.json";v=json.loads(f.read_text());v["pid"]="111";write(f,v)
        self.case(mutate,"Tap evidence mismatch")
    def test_wrong_frame(self):
        self.case(lambda p,r:shutil.copyfile(r/"launch.png",r/"battle-resumed-pending.png"),"Final frame does not match trace")
    def test_reference_extra_move(self):
        def mutate(p,r):
            f=p/"reference.json";v=json.loads(f.read_text());v["after_a"]["units"][2]["pos"]=[4,2];write(f,v)
        self.case(mutate,"Unexpected extra unit action")
    def test_rehashed_startup_while_app_running(self):
        def mutate(p,r):
            s=r/"startup-preflight.json";v=json.loads(s.read_text());v["samples"][-1]["game_pid"]="111";write(s,v)
            q=r/"pending-order-receipt.json";d=json.loads(q.read_text());d["startup_sha256"]=audit.digest(s);write(q,d)
        self.case(mutate,"startup did not stabilize")
    def test_refuses_archived_broadcast_failure(self):
        self.case(lambda p,r:write(r/"startup-broadcast-failure.json",{"kind":"timeout"}),"Startup broadcast failure evidence present")
    def test_bad_launch_pid(self):
        self.case(lambda p,r:(r/"resume-pid.txt").write_text("222"),"Launch evidence mismatch")
    def test_rehashed_focus_wrong_pid(self):
        def mutate(p,r):
            f=r/"focus-tap-confirm_b-before.json";write(f,focus_sample("111"))
            q=r/"pending-order-receipt.json";d=json.loads(q.read_text());d["focus"]=focus_proof.manifest(r);write(q,d)
        self.case(mutate,"Archived focus failed")
    def test_manual_listing_validation(self):
        trial.validate_listing(trial.qa.AUTO+"\n")
        for bad in ("", "ls: not found", trial.qa.AUTO+"\n"+trial.qa.MANUAL+".bak"):
            with self.assertRaises(ValueError): trial.validate_listing(bad)


if __name__=="__main__":
    unittest.main()
