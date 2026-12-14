"""Host-only pending order control-flow fixtures; not an Android execution."""
import copy
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image
import android_pending_order_trial as trial
import audit_android_pending_order as audit
from test_android_pending_order_audit import reference
from test_audit_android_active_battle import pattern

qa=trial.qa


class Clock:
    def __init__(self): self.now=0
    def monotonic(self): return self.now
    def sleep(self,n): self.now+=n


class Device:
    def __init__(self,ref,fault=None):
        self.ref,self.fault=ref,fault
        self.sdk="33"
        self.calls=[]
        self.next_tap=0
        self.selected=None
        self.pending=None
        self.state=None
        self.screen="stopped"
        self.process=""
        self.launches=0
        buffer=io.BytesIO()
        Image.new("RGB",(2280,1080),(30,80,50)).save(buffer,format="PNG")
        self.png=buffer.getvalue()

    def string(self,*a):
        self.calls.append(a)
        if a[:2]==("shell","getprop"):
            return {"ro.kernel.qemu":"0" if self.fault=="physical" else "1",
                    "ro.boot.qemu":"0","ro.product.cpu.abilist":"x86_64,x86",
                    "ro.build.version.sdk":self.sdk, "sys.boot_completed":"0" if self.fault=="boot_unstable" else "1",
                    "init.svc.bootanim":"" if self.sdk=="36" else "stopped"}[a[2]]
        if a==("shell","ps","-A","-o","NAME"):
            return "NAME\ninit\nlauncher\n"
        if a[:4]==("shell","pm","list","packages"):
            return "package:"+qa.PKG if self.fault=="installed" else ""
        if a[0]=="install": return "Success"
        if a[:3]==("shell","cmd","package"): return qa.PKG+"/.Game"
        if a[:3]==("shell","am","start"):
            self.launches+=1
            if self.screen=="background":
                self.screen="battle"
                if self.fault=="resume_pid": self.process="222"
                if self.fault=="lost_pending": self.pending=None
            elif self.screen=="stopped":
                self.process="111" if self.launches==1 else "333"
                self.screen="home"
            else:
                raise AssertionError("Unexpected launch: "+self.screen)
            return "Status: ok"
        if a[:2]==("shell","pidof"):
            if self.launches==2 and self.screen=="stopped":
                if self.fault=="stop_adb_error": raise subprocess.CalledProcessError(2,a)
                if self.fault=="stop_empty_success": return ""
                if self.fault=="stop_error_output": raise subprocess.CalledProcessError(1,a,output=b"error")
                if self.fault=="stop_error_stderr": raise subprocess.CalledProcessError(1,a,stderr=b"error: device offline")
                raise subprocess.CalledProcessError(1,a,output=b"")
            return self.process
        if a[:3]==("shell","dumpsys","activity"):
            if self.screen=="background" and self.fault=="empty_background": return ""
            if self.screen=="background" and self.fault=="ambiguous_background": return "topResumedActivity: launcher/.Home\nResumedActivity: other/.Home"
            if self.fault=="final_activity" and self.next_tap==14 and self.calls.count(("shell","run-as",qa.PKG,"ls","-1","files"))==15:
                return "mResumedActivity: "+qa.PKG+"/.Other"
            if self.fault=="dispatch_activity" and self.next_tap==4 and self.calls.count(("exec-out","screencap","-p"))>=9:
                return "mResumedActivity: "+qa.PKG+"/.Other"
            return "mResumedActivity: launcher/.Home" if self.screen=="background" else "mResumedActivity: "+qa.PKG+"/.Game"
        if a[:3]==("shell","dumpsys","window"):
            if self.fault=="final_activity" and self.next_tap==14 and self.calls.count(("shell","run-as",qa.PKG,"ls","-1","files"))==15:
                return "mCurrentFocus=Window{ "+qa.PKG+"/.Other}"
            if self.fault=="dispatch_activity" and self.next_tap==4 and self.calls.count(("exec-out","screencap","-p"))>=9:
                return "mCurrentFocus=Window{ "+qa.PKG+"/.Other}"
            return "mCurrentFocus=Window{ launcher/.Home}" if not self.process else "mCurrentFocus=Window{ "+qa.PKG+"/.Game}"
        if a[:4]==("shell","run-as",qa.PKG,"ls"):
            if self.fault=="missing_listing": return "ls: failed"
            return qa.AUTO+("\n"+qa.MANUAL+".bak" if self.fault=="manual_slot" else "")
        if a[:2]==("logcat","-d"):
            if "-b" not in a:
                if self.fault=="late_pid": self.process="999"
                if self.fault=="log_failure": raise subprocess.CalledProcessError(2,a)
                if self.fault=="runtime": return "SCRIPT ERROR: fixture"
            return "am_anr "+qa.PKG if self.fault=="anr" and "-b" in a else ""
        raise AssertionError(a)

    def raw(self):
        return json.dumps(self.ref[self.state],sort_keys=True).encode()

    def adb(self,*a,**kwargs):
        self.calls.append(a)
        if a==("shell","am","wait-for-broadcast-idle"):
            assert kwargs=={"timeout":qa.startup_proof.BROADCAST_TIMEOUT_SECONDS}
            if self.fault=="broadcast_timeout":
                raise subprocess.TimeoutExpired(a,kwargs["timeout"],output=b"Waiting for queue",stderr=b"partial")
            return b"not idle" if self.fault=="broadcasts_busy" else b"All broadcast queues are idle!\n"
        if a==("exec-out","screencap","-p"): return self.png
        if a[:4]==("exec-out","run-as",qa.PKG,"cat"):
            assert a[4]=="files/"+qa.AUTO
            return self.raw()
        if a[:3]==("shell","settings","put") or a==("logcat","-c"): return b""
        if a==("shell","input","keyevent","KEYCODE_BACK"):
            assert trial.POINTS[self.next_tap]=="cancel_a" and self.screen=="battle"
            self.next_tap+=1
            if self.fault!="ignored_cancel": self.pending=None
            return b""
        if a==("shell","input","keyevent","KEYCODE_HOME"):
            self.screen="background";return b""
        if a[:3]==("shell","am","force-stop"):
            if self.fault!="stop_failed":
                self.screen="stopped";self.process=""
                if self.fault!="cold_pending": self.selected=self.pending=None
            return b""
        if a[:3]==("shell","input","tap"):
            name=trial.POINTS[self.next_tap];self.next_tap+=1
            p=self.ref["points"][name]
            assert a[3:5]==(str(round(2280*p[0])),str(round(1080*p[1]))),name
            if name in ("home","home_cold"):
                assert self.screen=="home";self.screen="battle"
            elif name=="end_initial":
                self.state="baseline"
            elif name in ("select_a","select_b","select_b_cold"):
                self.selected="A" if name=="select_a" else "B";self.pending=None
            elif name=="cancel_a":
                if self.fault!="ignored_cancel": self.pending=None
            else:
                # An unselected destination cannot create or commit an order.
                if self.selected:
                    if self.pending==self.selected or self.fault=="preview_commits":
                        self.state="after_a" if self.selected=="A" else "after_b"
                        self.pending=self.selected=None
                    else: self.pending=self.selected
            return b""
        raise AssertionError(a)

    def frame(self,out,stage,pid,reference=None,changed=False):
        qa.focus(pid)
        expected="home" if stage in ("launch","cold-home") else "battle"
        assert self.screen==expected,(self.screen,stage)
        p=out/(stage+".png");p.write_bytes(self.png);return p


class PendingHostTests(unittest.TestCase):
    def exercise(self,fault=None,message=None,*,cancel_with_back=False):
        ref=reference();device=Device(ref,fault);clock=Clock()
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);path=root/"ref.json";apk=root/"test.apk";out=root/"out"
            path.write_text(json.dumps(ref));apk.write_bytes(b"synthetic APK")
            with patch.object(qa,"adb",device.adb),patch.object(qa,"string",device.string), \
                 patch.object(qa,"await_frame",device.frame), \
                 patch.object(trial.time,"monotonic",clock.monotonic),patch.object(trial.time,"sleep",clock.sleep):
                if fault:
                    error=subprocess.CalledProcessError if fault=="log_failure" else ValueError
                    with self.assertRaisesRegex(error,message): trial.run(apk,path,out,cancel_with_back=cancel_with_back)
                    self.assertFalse((out/"pending-order-receipt.json").exists())
                else:
                    trial.run(apk,path,out,cancel_with_back=cancel_with_back)
                    receipt=json.loads((out/"pending-order-receipt.json").read_text())
                    self.assertEqual(receipt["schema"],5 if cancel_with_back else 4)
                    trial.back_action.validate_contract(receipt,len(trial.POINTS),cancel_with_back)
                    action=json.loads((out/"cancel_a-tap.json").read_text())
                    expected=trial.back_action.action_record("cancel_a",ref["points"]["cancel_a"],"111",cancel_with_back)
                    if cancel_with_back:
                        expected["captures"]=trial.back_action.capture_receipt(out,"cancel_a")
                    self.assertEqual(action,expected)
                    self.assertEqual(len(receipt["focus"]),43 if cancel_with_back else 29)
                    self.assertTrue((out/"final-logcat.txt").exists())
                    self.assertEqual(receipt["stop_evidence"],qa.validate_stopped(out))
                    self.assertEqual(receipt["terminal_evidence"],trial.back_action.terminal_receipt(out))
                    self.assertEqual(json.loads((out/"focus-final.json").read_text())["pid"],"333")
                    self.assertEqual(receipt["startup_sha256"],trial.sha((out/"startup-preflight.json").read_bytes()))
                    trial.validate_startup(json.loads((out/"startup-preflight.json").read_text()))
                    self.assertEqual(receipt["original_pid"],"111")
                    self.assertEqual(receipt["cold_pid"],"333")
                    self.assertEqual(receipt["taps"],13 if cancel_with_back else 14)
                    self.assertEqual(sum(a[:3]==("shell","input","tap") for a in device.calls),receipt["taps"])
                    self.assertEqual(device.calls.count(("shell","input","keyevent","KEYCODE_BACK")),int(cancel_with_back))
                    self.assertEqual(set(receipt["checkpoints"]),set(audit.CHECKPOINTS))
                    self.assertEqual(device.next_tap,14)
                    self.assertEqual(device.launches,3)
                    for name,state in audit.CHECKPOINTS.items():
                        raw=(out/(name+".json")).read_bytes()
                        self.assertEqual(json.loads(raw),ref[state])
                        self.assertEqual(receipt["checkpoints"][name],trial.sha(raw))
                        self.assertEqual((out/(name+"-files.txt")).read_text().strip(),qa.AUTO)
            if fault=="dispatch_activity":
                self.assertNotIn(("shell","input","keyevent","KEYCODE_BACK"),device.calls)
            if fault=="runtime":
                self.assertIn("SCRIPT ERROR",(out/"final-logcat.txt").read_text())
            if fault=="broadcast_timeout":
                self.assertEqual(device.launches,0)
                self.assertEqual(device.calls.count(("shell","am","wait-for-broadcast-idle")),1)
                failure=json.loads((out/"startup-broadcast-failure.json").read_text())
                self.assertEqual(failure,dict(kind="timeout",limit_seconds=180,returncode=None,stdout="Waiting for queue",stderr="partial"))
            if fault in ("broadcasts_busy","boot_unstable"):
                self.assertEqual(device.launches,0)
                self.assertTrue((out/"startup-preflight.json").is_file())
            if fault in ("physical","installed"):
                self.assertFalse(any(a[0]=="install" for a in device.calls))
            self.assertFalse(any(a[:3]==("shell","pm","clear") or a[0]=="uninstall"
                                 or (a[:3]==("shell","run-as",qa.PKG) and a[3]!="ls")
                                 for a in device.calls))

    def test_success(self): self.exercise()
    def test_native_back_success(self): self.exercise(cancel_with_back=True)
    def test_native_back_ignored(self): self.exercise("ignored_cancel","Uncommitted order changed autosave: restaged-a",cancel_with_back=True)
    def test_refuses_physical(self): self.exercise("physical","Refusing non-QA emulator")
    def test_refuses_existing(self): self.exercise("installed","Refusing existing package")
    def test_broadcasts_busy(self): self.exercise("broadcasts_busy","Install broadcasts did not settle")
    def test_broadcast_timeout(self): self.exercise("broadcast_timeout","Install broadcast synchronization failed: timeout",cancel_with_back=True)
    def test_boot_unstable(self): self.exercise("boot_unstable","Emulator startup did not stabilize")
    def test_preview_autocommit(self): self.exercise("preview_commits","Uncommitted order changed autosave: preview-a")
    def test_cancel_ignored(self): self.exercise("ignored_cancel","Uncommitted order changed autosave: restaged-a")
    def test_resume_pid_changed(self): self.exercise("resume_pid","Resume restarted game")
    def test_resume_lost_pending(self): self.exercise("lost_pending","Expected actual on-device save never appeared")
    def test_force_stop_failed(self): self.exercise("stop_failed","Force-stop absence not confirmed")
    def test_cold_pending_leak(self): self.exercise("cold_pending","Uncommitted order changed autosave: cold-unselected-destination")
    def test_listing_failure(self): self.exercise("missing_listing","Missing autosave")
    def test_manual_backup_created(self): self.exercise("manual_slot","Unexpected manual save")
    def test_runtime_anr(self): self.exercise("anr","Crash/ANR")
    def test_native_back_empty_background(self): self.exercise("empty_background","foreign background activity",cancel_with_back=True)
    def test_native_back_ambiguous_background(self): self.exercise("ambiguous_background","foreign background activity",cancel_with_back=True)
    def test_native_back_dispatch_activity_changed(self): self.exercise("dispatch_activity","foreground activity changed",cancel_with_back=True)
    def test_force_stop_adb_error(self): self.exercise("stop_adb_error","Force-stop absence not confirmed")
    def test_force_stop_empty_success(self): self.exercise("stop_empty_success","Force-stop absence not confirmed")
    def test_force_stop_error_output(self): self.exercise("stop_error_output","Force-stop absence not confirmed")
    def test_force_stop_error_stderr(self): self.exercise("stop_error_stderr","Force-stop absence not confirmed",cancel_with_back=True)
    def test_final_log_read_failure(self): self.exercise("log_failure","returned non-zero exit status 2",cancel_with_back=True)
    def test_final_log_runtime_error(self): self.exercise("runtime","Runtime error",cancel_with_back=True)
    def test_final_pid_changed(self):
        for back in (False,True):
            with self.subTest(back=back): self.exercise("late_pid","Final pending-order process changed",cancel_with_back=back)
    def test_final_activity_changed(self):
        for back in (False,True):
            with self.subTest(back=back): self.exercise("final_activity","foreground activity changed",cancel_with_back=back)

    def test_full_producer_to_audit_both_cancellation_modes(self):
        # Use the real frame recognizer and audit, not the simplified frame
        # stub used by the other host-only control-flow tests.
        class VisualDevice(Device):
            def __init__(self, ref, images):
                super().__init__(ref)
                self.images=images
            def adb(self,*a,**kwargs):
                if a==("exec-out","screencap","-p"):
                    self.calls.append(a)
                    return self.images[self.screen]
                return super().adb(*a,**kwargs)
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);path=root/"ref.json";apk=root/"test.apk"
            ref=reference();path.write_text(json.dumps(ref));apk.write_bytes(b"synthetic APK")
            images={}
            for mode in ("home","battle"):
                image=root/(mode+".png");pattern(image,mode);images[mode]=image.read_bytes()
            for back,sdk in ((False,"33"),(True,"33"),(True,"36")):
                with self.subTest(cancel_with_back=back,sdk=sdk):
                    out=root/(("back" if back else "touch")+sdk)
                    device=VisualDevice(ref,images);device.sdk=sdk;clock=Clock()
                    with patch.dict("os.environ",{"TARVOKA_QA_EXPECTED_SDK":sdk}), \
                         patch.object(qa,"adb",device.adb),patch.object(qa,"string",device.string), \
                         patch.object(trial.time,"monotonic",clock.monotonic),patch.object(trial.time,"sleep",clock.sleep):
                        trial.run(apk,path,out,cancel_with_back=back)
                    result=audit.audit(apk,path,out,cancel_with_back=back,require_trace=True,expected_sdk=sdk)
                    if sdk=="36":
                        startup=json.loads((out/"startup-preflight.json").read_text())
                        self.assertEqual(startup["expected_sdk"],"36")
                        self.assertTrue(all("process_names" in row for row in startup["samples"]))
                        with self.assertRaisesRegex(ValueError,"Invalid emulator isolation"):
                            audit.audit(apk,path,out,cancel_with_back=back,require_trace=True)
                        for bad in ("", "NAME\ninit\nbootanimation\n"):
                            changed=copy.deepcopy(startup)
                            for row in changed["samples"]:row["process_names"]=bad
                            with self.assertRaisesRegex(ValueError,"Emulator startup did not stabilize"):
                                trial.validate_startup(changed,"36")
                    self.assertEqual(result["checkpoints"],15)
                    self.assertEqual(len(result["frames"]),12)
                    self.assertEqual(result["focus_samples"],103 if back else 89)
                    self.assertEqual(result["taps"],13 if back else 14)
                    if back:
                        self.assertEqual(result["back_events"],1)

    def test_reference_mutations(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/"ref.json"
            ref=reference()
            for change,error in (
                (lambda x:x["after_a"]["units"].append(copy.deepcopy(x["after_a"]["units"][0])),"shape"),
                (lambda x:x["after_b"].update(terrain=[[1]]),"terrain change"),
                (lambda x:x["after_b"]["units"][1].update(hp=1),"other unit attributes"),
                (lambda x:x["points"].update(select_a=[.99,.99]),"map anchor"),
            ):
                bad=copy.deepcopy(ref);change(bad);p.write_text(json.dumps(bad))
                with self.assertRaisesRegex(ValueError,error): trial.load_reference(p)
            p.write_text(json.dumps(ref));self.assertEqual(trial.load_reference(p),ref)


if __name__=="__main__":
    unittest.main()
