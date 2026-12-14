#!/usr/bin/env python3
"""Fail-closed fixtures for actual menu action geometry (no device claim)."""
import copy
import json
import unittest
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

if __name__=="__main__":unittest.main(verbosity=2)
