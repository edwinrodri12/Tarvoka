#!/usr/bin/env python3
"""Fail-closed fixtures for actual menu action geometry (no device claim)."""
import copy
import json
import unittest
import tempfile
from pathlib import Path
from PIL import Image
from unittest.mock import patch
import android_nav_visible_guard as nav
import android_safe_menu_runtime as proof

PID="101"
RAW="1,0,0,2280,1080,0,0,2280,1014"

def row(screen="home"):
    controls={}
    for index,key in enumerate(sorted(proof.TARGETS[screen])):
        controls[key]={"rect":[50,100+50*index,200,46],"clip":[20,90,500,550],"scroll":True,"disabled":False}
    result={"screen":screen,"snapshot":RAW,"viewport":[0,0,1520,720],
            "safe":[0,0,1520,1006/1.5],"root":[0,0,1520,720],"controls":controls}
    if screen=="home":
        result.update(scroll_y=0,scroll_rect=[20,90,500,550])
        controls["continue"]={"rect":[1250,30,200,48],"clip":[0,0,1520,720],"scroll":False,"disabled":False}
    return result

def native(pid=PID,raw=RAW):return f"I/TARVOKA_SAFE_INSETS( {pid}): {raw}"
def menu(value,pid=PID):return f"I/godot ( {pid}): TARVOKA_SAFE_MENU "+json.dumps(value)

class TestMenuProof(unittest.TestCase):
    def test_all_eight_target_inventories(self):
        for screen in proof.TARGETS:
            value=row(screen)
            self.assertEqual(set(proof.geometry(value,nav.fixture())),proof.TARGETS[screen])
            for key in proof.TARGETS[screen]:
                self.assertEqual(proof.next_action(value,nav.fixture(),key)["kind"],"tap")
    def test_clipped_target_scrolls_in_correct_direction(self):
        value=row()
        value["controls"]["credits"]["rect"][1]=680
        result=proof.next_action(value,nav.fixture(),"credits")
        self.assertEqual(result["kind"],"scroll")
        self.assertGreater(result["points"][1],result["points"][3])
        value["controls"]["credits"]["rect"][1]=0
        result=proof.next_action(value,nav.fixture(),"credits")
        self.assertLess(result["points"][1],result["points"][3])
        value["controls"]["credits"]["rect"][1]=630
        self.assertEqual(proof.next_action(value,nav.fixture(),"credits")["kind"],"scroll")
    def test_reset_scroll_requires_actual_position(self):
        value=row()
        with self.assertRaisesRegex(ValueError,"Unexpected home scroll reset"):
            proof.reset_action(value,nav.fixture())
        value["scroll_y"]=48
        result=proof.reset_action(value,nav.fixture())
        self.assertLess(result["points"][1],result["points"][3])
    def test_fixed_target_and_scroll_viewport_overlap(self):
        value=row()
        value["controls"]["continue"]["rect"][1]=650
        with self.assertRaisesRegex(ValueError,"Fixed menu button"):
            proof.geometry(value,nav.fixture())
        value=row()
        value["controls"]["credits"]["clip"][3]=700
        with self.assertRaisesRegex(ValueError,"Scroll viewport"):
            proof.geometry(value,nav.fixture())
    def test_missing_disabled_undersized_and_wrong_root(self):
        value=row();value["controls"].pop("credits")
        with self.assertRaisesRegex(ValueError,"target inventory"):
            proof.geometry(value,nav.fixture())
        value=row();value["controls"]["credits"]["disabled"]=True
        with self.assertRaisesRegex(ValueError,"disabled"):
            proof.next_action(value,nav.fixture(),"credits")
        value=row();value["controls"]["continue"]["rect"][3]=10
        with self.assertRaisesRegex(ValueError,"Undersized"):
            proof.geometry(value,nav.fixture())
        value=row();value["root"][3]=650
        with self.assertRaisesRegex(ValueError,"not full"):
            proof.geometry(value,nav.fixture())
    def test_projection_and_system_bar_visibility(self):
        value=row();value["safe"][3]-=10
        with self.assertRaisesRegex(ValueError,"projection mismatch"):
            proof.geometry(value,nav.fixture())
        with self.assertRaisesRegex(ValueError,"visibility"):
            proof.geometry(row(),nav.fixture(nav="false"))
        value=row();value["snapshot"]=RAW.replace("1014","1080")
        with self.assertRaisesRegex(ValueError,"outside measured"):
            proof.geometry(value,nav.fixture())
    def test_log_native_order_and_foreign_identity(self):
        log="\n".join([native(),menu(row()),menu(row("story"))])
        self.assertEqual(proof.latest(log,PID)["screen"],"story")
        for bad in (menu(row()),native("999")+"\n"+menu(row()),native()+"\n"+menu(row(),"999"),
                    log+"\n"+native(raw=RAW.replace("1014","1000"))):
            with self.assertRaises(ValueError):proof.latest(bad,PID)
    def test_save_evidence_digest(self):
        import base64,hashlib
        raw=b'{"synthetic":true}'
        valid={proof.qa.AUTO:{"sha256":hashlib.sha256(raw).hexdigest(),"bytes":base64.b64encode(raw).decode()}}
        proof.validate_slots(valid)
        bad=copy.deepcopy(valid);bad[proof.qa.AUTO]["bytes"]="YQ=="
        with self.assertRaisesRegex(ValueError,"digest|evidence"):
            proof.validate_slots(bad)
        with self.assertRaisesRegex(ValueError,"slot names"):
            proof.validate_slots({"foreign":valid[proof.qa.AUTO]})


class Clock:
    def __init__(self):self.now=0
    def monotonic(self):return self.now
    def sleep(self,n):self.now+=n


class ReadinessTests(unittest.TestCase):
    def test_delayed_initial_geometry_beyond_old_eight_second_budget(self):
        clock=Clock()
        valid=native()+"\n"+menu(row())
        def log(_):return valid if clock.now>=14 else "I/Godot( 101): Initializing"
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof,"read_log",side_effect=log):
            raw,actual=proof.await_row(PID,"home",timeout=120)
        self.assertEqual(clock.now,14)
        self.assertEqual(raw,valid)
        self.assertEqual(actual,row())

    def test_stale_same_screen_then_actual_scroll(self):
        clock=Clock();start=row();end=copy.deepcopy(start);end["scroll_y"]=25
        first=native()+"\n"+menu(start)
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof,"read_log",side_effect=lambda _:first if clock.now<4 else first+"\n"+menu(end)):
            _,actual=proof.await_row(PID,"home",start,timeout=10)
        self.assertEqual(clock.now,4)
        self.assertEqual(actual,end)

    def test_timeout_preserves_last_rejection_reason(self):
        clock=Clock()
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof,"read_log",return_value=native()):
            with self.assertRaisesRegex(ValueError,"Timed out.*No current same-PID menu receipt"):
                proof.await_row(PID,"home",timeout=2)
        self.assertEqual(clock.now,2)

    def test_wrong_destination_is_not_accepted(self):
        clock=Clock()
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof,"read_log",return_value=native()+"\n"+menu(row("story"))):
            with self.assertRaisesRegex(ValueError,"Observed screen story; expected changed home"):
                proof.await_row(PID,"home",timeout=2)

    def test_crash_or_process_change_fail_immediately(self):
        clock=Clock()
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value="202"),patch.object(proof,"read_log") as read:
            with self.assertRaisesRegex(ValueError,"PID changed"):
                proof.await_row(PID,"home")
            read.assert_not_called()
        self.assertEqual(clock.now,0)
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof,"read_log",return_value="E/godot( 101): SCRIPT ERROR: invalid control"):
            with self.assertRaisesRegex(ValueError,"Runtime error"):
                proof.await_row(PID,"home")
        self.assertEqual(clock.now,0)

    def test_timeout_bounds(self):
        for timeout in (0,-1,121):
            with self.assertRaisesRegex(ValueError,"Invalid menu readiness timeout"):
                proof.await_row(PID,"home",timeout=timeout)


class StableViewportTests(unittest.TestCase):
    COMPONENT=proof.qa.PKG+"/com.godot.game.GodotApp"
    def focus(self,pid):
        return {"pid":pid,"activities":"topResumedActivity=ActivityRecord{abc u0 "+self.COMPONENT+" t1}",
                "windows":"mCurrentFocus=Window{abc u0 "+self.COMPONENT+"}\n"+nav.fixture()}

    def test_real_failure_shape_sequence_rejected_until_two_stable_samples(self):
        clock=Clock()
        def log(_):
            i=min(int(clock.now*2),5)
            value=row("factions")
            value["root"][3]=[2035,1624,1213,802,720,720][i]
            return native()+"\n"+menu(value)
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof.qa,"focus",side_effect=self.focus),patch.object(proof,"read_log",side_effect=log):
            _,actual,_=proof.await_stable(PID,self.COMPONENT,"factions")
        self.assertEqual(clock.now,2.5)
        self.assertEqual(actual["root"],[0,0,1520,720])

    def test_invalid_transient_resets_streak(self):
        clock=Clock()
        def log(_):
            value=row("factions")
            if clock.now==.5:value["root"][3]=802
            return native()+"\n"+menu(value)
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof.qa,"focus",side_effect=self.focus),patch.object(proof,"read_log",side_effect=log):
            proof.await_stable(PID,self.COMPONENT,"factions")
        self.assertEqual(clock.now,1.5)

    def test_persistent_oversize_never_accepted(self):
        clock=Clock();value=row("factions");value["root"][3]=2035
        with patch.object(proof,"time",clock),patch.object(proof.qa,"pid",return_value=PID),patch.object(proof.qa,"focus",side_effect=self.focus),patch.object(proof,"read_log",return_value=native()+"\n"+menu(value)):
            with self.assertRaisesRegex(ValueError,"Timed out.*Opaque menu root not full"):
                proof.await_stable(PID,self.COMPONENT,"factions",timeout=3)

class ArchiveTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.folder=self.root/"safe-menu";self.folder.mkdir()
        self.component=proof.qa.PKG+"/com.godot.game.GodotApp"
        self.write(self.root/"pending-order-receipt.json",{"schema":7,"status":"PASS","physical_phone":False,"original_pid":PID,"cold_pid":"202"})
        (self.root/"launcher.txt").write_text(self.component+"\n")
        self.write(self.folder/"slots-before.json",{})
        self.write(self.folder/"slots-after.json",{})
        logs=[native(),menu(row())]
        self.write(self.folder/"ready-focus.json",self.focus(PID))
        self.log(self.folder/"ready.log",logs)
        i=0
        for screen,target,destination in proof.ROUTES:
            current=row(screen)
            folder=self.folder/f"{i:02d}";folder.mkdir()
            self.log(folder/"before.log",logs);self.log(folder/"dispatch.log",logs)
            for phase in ("before","dispatch","after"):
                self.write(folder/(phase+"-focus.json"),self.focus(PID))
            action=proof.next_action(current,nav.fixture(),target)
            self.write(folder/"action.json",{"screen":screen,"target":target,"destination":destination,**action})
            Image.new("RGB",(2280,1080),(25,50,75)).save(folder/"before.png")
            Image.new("RGB",(2280,1080),(75,50,25)).save(folder/"after.png")
            logs.append(menu(row(destination)))
            self.log(folder/"after.log",logs)
            i+=1
        self.write(self.folder/"routes.json",{"actions":i,"route_taps":len(proof.ROUTES),"pid":PID})
        cold=[native("202"),menu(row(),"202")]
        self.log(self.folder/"home-entry.log",logs)
        self.log(self.folder/"home_cold-entry.log",cold)
        self.log(self.root/"final-logcat.txt",logs+cold)
        for name,pid in (("home",PID),("home_cold","202")):
            self.write(self.root/f"focus-tap-{name}-dispatch.json",self.focus(pid))
            self.write(self.root/f"{name}-tap.json",{"pid":pid,"physical":proof.next_action(row(),nav.fixture(),"continue")["points"]})

    def focus(self,pid):
        return {"pid":pid,"activities":"topResumedActivity=ActivityRecord{abc u0 "+self.component+" t1}",
                "windows":"mCurrentFocus=Window{abc u0 "+self.component+"}\n"+nav.fixture()}

    def write(self,path,value):path.write_text(json.dumps(value))
    def log(self,path,lines):path.write_text("\n".join(lines)+"\n")
    def replace(self,path,value,reason):
        old=path.read_bytes()
        try:
            path.write_bytes(value)
            with self.assertRaisesRegex(ValueError,reason):proof.audit(self.root)
        finally:path.write_bytes(old)

    def test_full_synthetic_route_archive(self):
        result=proof.audit(self.root)
        self.assertEqual(result["route_taps"],14)
        self.assertEqual(result["verified_focus_phases"],42)
        self.assertTrue(result["terminal_log_prefixes_verified"])
        self.assertFalse(result["production_approved"])

    def test_reject_wrong_dispatch_action_and_foreign_focus(self):
        folder=self.folder/"00"
        path=folder/"action.json";action=json.loads(path.read_bytes());action["points"][0]+=1
        self.replace(path,json.dumps(action).encode(),"differs from measured")
        path=folder/"dispatch-focus.json"
        self.replace(path,json.dumps(self.focus("999")).encode(),"process identity")
        f=self.focus(PID);f["windows"]=f["windows"].replace("1014","1000")
        self.replace(path,json.dumps(f).encode(),"bar geometry changed")

    def test_reject_nonterminal_or_stale_log(self):
        p=self.folder/"00/after.log"
        stale=(self.folder/"00/before.log").read_bytes()
        self.replace(p,stale,"did not change")
        p=self.folder/"00/dispatch.log"
        self.replace(p,(self.folder/"00/after.log").read_bytes(),"layout changed")
        p=self.root/"final-logcat.txt"
        lines=p.read_text().splitlines()
        self.replace(p,("\n".join(lines[:-3]+lines[-2:])+"\n").encode(),"prefix")

    def test_reject_repeated_raster_and_missing_evidence(self):
        d=self.folder/"00"
        self.replace(d/"after.png",(d/"before.png").read_bytes(),"No decoded menu visual change")
        p=d/"dispatch.log";original=p.read_bytes()
        p.unlink()
        try:
            with self.assertRaisesRegex(ValueError,"Wrong menu action evidence"):proof.audit(self.root)
        finally:p.write_bytes(original)

    def test_reject_mutated_slots_and_noncanonical_receipt(self):
        import base64,hashlib
        raw=b'{"new":true}'
        changed={proof.qa.AUTO:{"sha256":hashlib.sha256(raw).hexdigest(),"bytes":base64.b64encode(raw).decode()}}
        self.replace(self.folder/"slots-after.json",json.dumps(changed).encode(),"slot bytes changed")
        p=self.root/"pending-order-receipt.json";receipt=json.loads(p.read_bytes());receipt["status"]="FAILED"
        self.replace(p,json.dumps(receipt).encode(),"not approved")

if __name__=="__main__":unittest.main(verbosity=2)
