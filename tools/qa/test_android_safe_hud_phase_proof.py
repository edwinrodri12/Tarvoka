#!/usr/bin/env python3
import copy
import json
import tempfile
import unittest
from pathlib import Path
import android_nav_visible_guard as nav
import android_safe_hud_phase_proof as proof

PID="101"
RAW="1,0,0,2280,1080,0,0,2280,1014"
ROW={"snapshot":RAW,"viewport":[0,0,1520,720],"safe":[0,0,1520,1006/1.5],"hud":[8,8,1504,662],
     "controls":{"end_turn_button":[1300,590,180,65],"menu_button":[1360,12,100,48],
                 "objective_button":[1220,12,100,48]}}
def line(pid,row):return f"I/godot ( {pid}): TARVOKA_SAFE_HUD "+json.dumps(row)
def native(pid,raw=RAW):return f"I/TARVOKA_SAFE_INSETS( {pid}): {raw}"
def state(pending):
    row=copy.deepcopy(ROW)
    if pending:row["controls"]["order_cancel"]=[900,80,100,48]
    return row
def action(name,pid):
    if name=="cancel_a":return {"name":name,"pid":pid,"physical":None,"method":"SYSTEM_EDGE_SWIPE","swipe":list(nav.SWIPE)}
    return {"name":name,"pid":pid,"physical":[2100,940] if name=="end_initial" else [900,400]}
def focus(pid):return {"pid":pid,"windows":nav.fixture()}

class Tests(unittest.TestCase):
    def verify(self,log,name="preview_a",phase="after"):
        return proof.verify(log,name,phase,PID,focus(PID),action(name,PID))
    def test_visibility_change_same_native(self):
        log="\n".join([native(PID),line(PID,state(False)),line(PID,state(True))])
        self.assertTrue(self.verify(log)["cancel_visible"])
        log+="\n"+line(PID,state(False))
        self.assertFalse(self.verify(log,"cancel_a","after")["cancel_visible"])
    def test_stale_or_wrong_phase(self):
        with self.assertRaisesRegex(ValueError,"visibility"):
            self.verify(native(PID)+"\n"+line(PID,state(False)))
        with self.assertRaisesRegex(ValueError,"current"):
            self.verify(native(PID)+"\n"+line(PID,state(True))+"\n"+native(PID,RAW.replace("1014","1000")))
    def test_order_and_foreign(self):
        for log in (line(PID,state(True))+"\n"+native(PID),native("999")+"\n"+line(PID,state(True))):
            with self.assertRaises(ValueError):self.verify(log)
    def test_overlapping_rect_and_hidden_system_bar(self):
        row=state(True);row["controls"]["order_cancel"]=[900,640,100,60]
        with self.assertRaisesRegex(ValueError,"outside"):
            self.verify(native(PID)+"\n"+line(PID,row))
        with self.assertRaisesRegex(ValueError,"visibility"):
            proof.verify(native(PID)+"\n"+line(PID,state(True)),"preview_a","after",PID,
                         {"pid":PID,"windows":nav.fixture(nav="false")},action("preview_a",PID))
    def test_archive_inventory_and_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            (root/"pending-order-receipt.json").write_text(json.dumps({"schema":7,"status":"PASS","original_pid":PID,"cold_pid":"202"}))
            logs={}
            for name,(before,after) in proof.ACTIONS.items():
                pid="202" if name in ("unselected_b_dest","restage_b","confirm_b") else PID
                logs.setdefault(pid,[native(pid)])
                a=action(name,pid)
                (root/f"{name}-tap.json").write_text(json.dumps(a))
                for phase,pending in zip(proof.PHASES,(before,after)):
                    logs[pid].append(line(pid,state(pending)))
                    (root/f"focus-tap-{name}-{phase}.json").write_text(json.dumps(focus(pid)))
                    proof.capture(root,name,phase,pid,focus(pid),a,"\n".join(logs[pid]))
            report=proof.audit(root)
            self.assertEqual(report["phases"],18)
            self.assertFalse(report["continuous_ui_certified"])
            p=root/"safe-action-phases/confirm_b-after.log"
            original=p.read_text()
            p.write_text(native("202")+"\n"+line("202",state(False)))
            with self.assertRaisesRegex(ValueError,"Nonmonotonic"):
                proof.audit(root)
            p.write_text(original)
            with self.assertRaises(FileExistsError):
                proof.capture(root,"confirm_b","after","202",focus("202"),action("confirm_b","202"),original)
            p.unlink()
            with self.assertRaisesRegex(ValueError,"inventory"):proof.audit(root)

if __name__=="__main__":unittest.main(verbosity=2)
