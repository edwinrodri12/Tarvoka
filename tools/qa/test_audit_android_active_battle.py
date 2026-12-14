#!/usr/bin/env python3
"""Synthetic archive fixtures; they do not execute Android."""
import hashlib
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageDraw

import audit_android_active_battle as audit
import android_active_battle_lifecycle as qa
from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction
from test_android_active_battle_host import reference, encoded, FakeDevice, Clock
from test_android_battle_focus import sample as focus_sample
import android_battle_focus as focus_proof

SHA = "a"*40


def write(path,value):
    path.write_text(json.dumps(value))


def pattern(path,mode):
    image=Image.new("RGB",(2280,1080),(10,20,30))
    draw=ImageDraw.Draw(image)
    for y in range(0,1080,24):
        for x in range(0,2280,30):
            v=70+(x*7+y*3)%155
            col={"home":(15,v//2,v),"command":(v,20,v//3),"battle":(20,v,35)}[mode]
            draw.rectangle((x,y,x+25,y+19),fill=col)
    gold=(241,213,140)
    if mode=="home":
        draw.rectangle((30,20,120,40),fill=gold)
    elif mode=="command":
        draw.rectangle((30,20,250,45),fill=gold)
        draw.rectangle((65,325,550,360),fill=gold)
    else:
        draw.rectangle((900,20,1200,60),fill=gold)
    image.save(path)


class AuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.template=Path(cls.tmp.name)/"template"
        cls.template.mkdir()
        apk=cls.template/"apk"; active=cls.template/"active"; root=active/"android"
        apk.mkdir();root.mkdir(parents=True)
        ref=reference()
        (apk/audit.APK).write_bytes(b"synthetic APK bytes, not Android")
        (apk/"source_commit.txt").write_text(SHA+"\n")
        (apk/"main-source.sha256").write_text("fixture-only manifest\n")
        apk_sha=audit.digest(apk/audit.APK)
        (apk/"apk.sha256").write_text(apk_sha+"  "+audit.APK+"\n")
        write(apk/"battle-reference.json",ref)
        (apk/"battle-reference.sha256").write_text(audit.digest(apk/"battle-reference.json")+"  battle-reference.json\n")
        for p in apk.iterdir():
            if p.name!=audit.APK: shutil.copyfile(p,active/p.name)
        saved={}
        for key,(filename,state) in audit.SAVES.items():
            raw=encoded(ref[state]);(root/(filename+".json")).write_bytes(raw)
            saved[key]=hashlib.sha256(raw).hexdigest()
        checks={}
        for name,key in audit.CHECKPOINTS.items():
            source=audit.SAVES[key][0]
            shutil.copyfile(root/(source+".json"),root/(name+".json"))
            checks[name]=saved[key]
        write(root/"startup-preflight.json",dict(broadcast_idle="All broadcast queues are idle!",
              samples=[dict(boot_completed="1",bootanim="stopped",game_pid="",windows="mCurrentFocus=Window{ launcher/.Home}") for _ in range(3)]))
        for stage,pid in (("initial","111"),("resume","111"),("cold","333")):
            (root/(stage+"-launch.txt")).write_text("Status: ok\n")
            (root/(stage+"-pid.txt")).write_text(pid+"\n")
        receipt=dict(schema=5,status="PASS",physical_phone=False,network={"mode":"normal","snapshots":{}},
              startup_sha256=audit.digest(root/"startup-preflight.json"),
              apk_sha256=apk_sha,original_pid="111",cold_pid="333",saves=saved,checkpoints=checks)
        for name,value in {"device-qemu.txt":"1\n0","device-abis.txt":"x86_64,x86","device-sdk.txt":"33",
                           "initial-packages.txt":"","install.txt":"Success","launcher.txt":qa.PKG+"/.Game",
                           "background-activities.txt":"mResumedActivity: com.android.launcher/.Home",
                           "events.txt":"","final-logcat.txt":"","network-mode.txt":"normal\n"}.items():
            (root/name).write_text(value)
        for mode in ("home","command","battle"): pattern(cls.template/(mode+".png"),mode)
        for stage,(previous,changed) in audit.STAGES.items():
            mode="home" if stage in ("launch","cold-home") else ("command" if stage=="command" else "battle")
            dest=root/(stage+".png")
            shutil.copyfile(cls.template/(mode+".png"),dest)
            marks=qa.surface_evidence(dest)
            qa.require_surface(stage,marks)
            evidence=inspect(dest)
            delta=difference_fraction(root/(previous+".png"),dest) if previous else None
            rows=[]
            pid="333" if stage in ("cold-home","battle-cold","battle-third") else "111"
            write(root/f"focus-{stage}-accepted.json",focus_sample(pid))
            for i in (1,2):
                write(root/f"focus-{stage}-attempt-{i:02d}.json",focus_sample(pid))
                name=f"{stage}-attempt-{i:02d}.png"
                shutil.copyfile(dest,root/name)
                rows.append(dict(file=name,pid="333" if stage in ("cold-home","battle-cold","battle-third") else "111",
                                 status="READY",surface=marks,evidence=evidence,delta=delta))
                if stage=="command":
                    rows[-1]["hud_clear"]=qa.command_hud_clear(root/(previous+".png"),dest)
            write(root/(stage+"-trace.json"),rows)
        for name,point in ref["points"].items():
            physical=list(qa.ANDROID_2D_MENU) if name=="menu_after_first" else [round(2280*point[0]),round(1080*point[1])]
            write(root/(name+"-tap.json"),dict(control=name,desktop_normalized=point,physical=physical,
                  pid="333" if name in ("home_relaunch","end_relaunch") else "111"))
            for suffix in ("before","after"):
                shutil.copyfile(cls.template/"home.png",root/f"{name}-{suffix}-tap.png")
                write(root/f"focus-tap-{name}-{suffix}.json",focus_sample("333" if name in ("home_relaunch","end_relaunch") else "111"))
        receipt["focus"]=focus_proof.manifest(root)
        write(root/"active-battle-receipt.json",receipt)

    def case(self,mutation=None,error=None,*,require_terminal=False):
        with tempfile.TemporaryDirectory() as temp:
            target=Path(temp)/"copy"
            shutil.copytree(self.template,target)
            apk=target/"apk"; active=target/"active"; root=active/"android"
            if mutation: mutation(apk,active,root)
            if error:
                with self.assertRaisesRegex(ValueError,error):
                    audit.audit(SHA,apk,active,require_terminal=require_terminal)
            else:
                result=audit.audit(SHA,apk,active,require_terminal=require_terminal)
                self.assertEqual(result["status"],"PASS")
                self.assertEqual(len(result["frames"]),10)
                self.assertEqual(result["taps"],8)
                self.assertEqual(len(result["checkpoints"]),6)
                self.assertEqual(result["focus_samples"],67 if require_terminal else 46)

    def test_valid_archive(self): self.case()
    @staticmethod
    def terminal_receipts(a,b,c):
        receipt=c/"active-battle-receipt.json";d=json.loads(receipt.read_text())
        (c/"background-pid.txt").write_text("111")
        (c/"stopped-pid.txt").write_bytes(b"")
        (c/"stopped-pid-status.txt").write_text("1")
        (c/"stopped-pid-stderr.txt").write_bytes(b"")
        sample=focus_sample("333")
        (c/"launcher.txt").write_text(qa.foreground_component(sample["activities"],sample["windows"]))
        write(c/"focus-final.json",sample)
        for trace in c.glob("*-trace.json"):
            rows=json.loads(trace.read_text())
            for row in rows:
                row["capture_sha256"]=audit.digest(c/row["file"])
                name="focus-"+Path(row["file"]).stem
                shutil.copyfile(c/(name+".json"),c/(name+"-after.json"))
            write(trace,rows)
        d.update(schema=6,terminal_evidence=qa.terminal_receipt(c),focus=focus_proof.manifest(c))
        write(receipt,d)

    def test_valid_terminal_archive(self):
        self.case(self.terminal_receipts,require_terminal=True)

    def test_terminal_rejects_missing_or_changed_post_capture_focus(self):
        for missing in (True,False):
            def mutate(a,b,c):
                self.terminal_receipts(a,b,c)
                path=c/"focus-battle-resumed-attempt-01-after.json"
                if missing: path.unlink()
                else: write(path,focus_sample("999"))
                receipt=c/"active-battle-receipt.json";d=json.loads(receipt.read_text())
                d["focus"]=focus_proof.manifest(c);write(receipt,d)
            with self.subTest(missing=missing):
                self.case(mutate,"Focus receipt inventory mismatch" if missing else "Archived focus failed",require_terminal=True)

    def test_legacy_not_new_certification(self):
        self.case(error="Required active battle terminal evidence missing",require_terminal=True)

    def test_rehashed_bad_terminal_evidence(self):
        for name,value,error in (("background-pid.txt","999","Background PID mismatch"),
                                 ("background-activities.txt","","foreign background activity"),
                                 ("stopped-pid-status.txt","2","Force-stop absence not confirmed"),
                                 ("stopped-pid.txt","111","Force-stop absence not confirmed"),
                                 ("stopped-pid-stderr.txt","error: device offline","Force-stop absence not confirmed"),
                                 ("events.txt","am_anr: "+qa.PKG,"Game crash/ANR"),
                                 ("final-logcat.txt","SCRIPT ERROR: late","Runtime error recorded"),
                                 ("launcher.txt",qa.PKG+"/.Other","Final battle foreground activity changed")):
            def mutate(a,b,c):
                self.terminal_receipts(a,b,c);(c/name).write_text(value)
                p=c/"active-battle-receipt.json";d=json.loads(p.read_text())
                d["terminal_evidence"]=qa.terminal_receipt(c);write(p,d)
            with self.subTest(name=name):
                self.case(mutate,error,require_terminal=True)

    def test_terminal_digest_mismatch(self):
        def mutate(a,b,c):
            self.terminal_receipts(a,b,c);(c/"final-logcat.txt").write_text("changed")
        self.case(mutate,"Terminal evidence digest mismatch",require_terminal=True)

    def test_full_producer_to_terminal_audit_both_modes(self):
        class VisualDevice(FakeDevice):
            def adb(self, *args, **kwargs):
                if args == ("exec-out", "screencap", "-p"):
                    self.commands.append(args)
                    return images[self.screen]
                return super().adb(*args, **kwargs)
        images={mode:(self.template/(mode+".png")).read_bytes() for mode in ("home","command","battle")}
        apk=self.template/"apk"
        ref=json.loads((apk/"battle-reference.json").read_text())
        for mode in ("normal","offline"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as temp:
                active=Path(temp)/"active";active.mkdir()
                for p in apk.iterdir():
                    if p.name!=audit.APK: shutil.copyfile(p,active/p.name)
                device=VisualDevice(ref);clock=Clock()
                with patch.object(qa,"string",device.string), patch.object(qa,"adb",device.adb), \
                     patch.object(qa.time,"monotonic",clock.monotonic), patch.object(qa.time,"sleep",clock.sleep):
                    qa.run(apk/audit.APK,apk/"battle-reference.json",active/"android",mode)
                result=audit.audit(SHA,apk,active,mode,require_terminal=True)
                self.assertEqual(len(result["frames"]),10)
                self.assertEqual(result["focus_samples"],67)
                self.assertEqual(result["network"]["offline_snapshots"],47 if mode=="offline" else 0)
                self.assertEqual(len(result["checkpoints"]),6)

    def test_full_trace_replays_rejected_attempt_and_detects_tampering(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            stage="launch"; source=self.template/"home.png"
            Image.new("RGB",(2280,1080),(0,0,0)).save(root/"launch-attempt-01.png")
            rows=[dict(file="launch-attempt-01.png",pid="111",status="REJECT",reason="black",
                       capture_sha256=audit.digest(root/"launch-attempt-01.png"))]
            for i in (2,3):
                file=f"launch-attempt-{i:02d}.png";shutil.copyfile(source,root/file)
                rows.append(dict(file=file,pid="111",status="READY",surface=qa.surface_evidence(root/file),
                                 evidence=inspect(root/file),delta=None,capture_sha256=audit.digest(root/file)))
            shutil.copyfile(source,root/"launch.png")
            trace=root/"launch-trace.json";write(trace,rows)
            def replay(): return audit.verified_trace(root,stage,"111",None,False,require_hashes=True)
            self.assertEqual(replay()["samples"],3)
            rejected=root/rows[0]["file"]; original=rejected.read_bytes()
            shutil.copyfile(source,rejected)
            with self.assertRaisesRegex(ValueError,"Trace capture digest mismatch"): replay()
            rows[0]["capture_sha256"]=audit.digest(rejected);write(trace,rows)
            with self.assertRaisesRegex(ValueError,"Rejected frame passed replay"): replay()
            rejected.write_bytes(original);rows[0]["capture_sha256"]=audit.digest(rejected);write(trace,rows)
            extra=root/"launch-attempt-99.png";shutil.copyfile(source,extra)
            with self.assertRaisesRegex(ValueError,"Trace capture inventory mismatch"): replay()
            extra.unlink()
            rejected.unlink()
            with self.assertRaisesRegex(ValueError,"Trace capture inventory mismatch"): replay()
            rejected.write_bytes(original)
            rows[0].pop("capture_sha256");write(trace,rows)
            with self.assertRaisesRegex(ValueError,"Trace capture digest mismatch"): replay()
            rows[0]=dict(rows[1],file="launch-attempt-01.png")
            shutil.copyfile(source,rejected);write(trace,rows)
            with self.assertRaisesRegex(ValueError,"Trace continued after acceptance"): replay()

    def test_refuses_archived_broadcast_failure(self):
        self.case(lambda a,b,c:write(c/"startup-broadcast-failure.json",{"kind":"timeout"}),"Startup broadcast failure evidence present")

    def test_bad_launch_pid(self):
        self.case(lambda a,b,c:(c/"resume-pid.txt").write_text("222"),"Launch evidence mismatch")
    def test_wrong_apk(self):
        self.case(lambda a,b,c:(a/audit.APK).write_bytes(b"changed"),"APK digest mismatch")
    def test_reference_identity(self):
        self.case(lambda a,b,c:(b/"battle-reference.json").write_text("{}"),"Shared artifact mismatch")
    def test_checkpoint_clobber(self):
        self.case(lambda a,b,c:shutil.copyfile(c/"third-auto.json",c/"cold-manual.json"),"Checkpoint bytes changed")
    def test_wrong_save_state(self):
        self.case(lambda a,b,c:shutil.copyfile(c/"first-auto.json",c/"third-auto.json"),"Saved state differs")
    def test_same_cold_pid(self):
        def mutate(a,b,c):
            p=c/"active-battle-receipt.json";d=json.loads(p.read_text());d["cold_pid"]=d["original_pid"];write(p,d)
        self.case(mutate,"Invalid process transition")
    def test_tap_wrong_coordinate(self):
        def mutate(a,b,c):
            p=c/"menu_after_first-tap.json";d=json.loads(p.read_text());d["physical"]=[2135,61];write(p,d)
        self.case(mutate,"Tap identity mismatch")
    def test_wrong_final_frame(self):
        self.case(lambda a,b,c:shutil.copyfile(c/"launch.png",c/"command.png"),"Final frame does not match")
    def test_trace_pid_changed(self):
        def mutate(a,b,c):
            p=c/"battle-resumed-trace.json";d=json.loads(p.read_text());d[-1]["pid"]="999";write(p,d)
        self.case(mutate,"Trace filename/PID mismatch")
    def test_external_vs_game_anr(self):
        self.case(lambda a,b,c:(c/"events.txt").write_text("am_anr: "+qa.PKG),"Game crash/ANR")
    def test_focus_archive_rejects_foreign_dialog_with_rehashed_receipt(self):
        def mutate(a,b,c):
            path=c/"focus-battle-resumed-accepted.json"
            data=json.loads(path.read_text())
            data["windows"]="mCurrentFocus=Window{2 u0 Application Not Responding: com.google.android.apps.nexuslauncher}"
            write(path,data)
            receipt=c/"active-battle-receipt.json"
            v=json.loads(receipt.read_text());v["focus"]=focus_proof.manifest(c);write(receipt,v)
        self.case(mutate,"EMULATOR_INFRASTRUCTURE_FAILURE")

    def test_wrong_surface_with_consistent_hash(self):
        def mutate(a,b,c):
            p=c/"command-trace.json";rows=json.loads(p.read_text())
            for row in rows:
                path=c/row["file"];shutil.copyfile(c/"launch.png",path)
                row["evidence"]=inspect(path);row["surface"]=qa.surface_evidence(path)
                row["delta"]=difference_fraction(c/"battle-first.png",path)
            shutil.copyfile(c/"launch.png",c/"command.png");write(p,rows)
        self.case(mutate,"Command identity missing")


if __name__=="__main__":
    unittest.main()
