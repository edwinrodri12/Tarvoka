#!/usr/bin/env python3
"""Host negative tests for the exact experimental native safe HUD adapter."""
import copy
import json
import tempfile
import unittest
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from install_android_safe_insets_lab import patch, A, NAME, CLASS, canonical
from audit_android_safe_hud_runtime import audit, parse_snapshot, logical_to_physical

MANIFEST=b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.example">
  <application android:label="Test">
    <activity android:name=".GodotApp" android:enableOnBackInvokedCallback="true" />
  </application>
</manifest>'''


class ManifestTests(unittest.TestCase):
    def test_only_metadata_delta(self):
        old=ET.fromstring(MANIFEST)
        new=ET.fromstring(patch(MANIFEST))
        app=new.find("application")
        entries=app.findall("meta-data")
        self.assertEqual(len(entries),1)
        self.assertEqual(entries[0].attrib,{A+"name":NAME,A+"value":CLASS})
        app.remove(entries[0])
        self.assertEqual(canonical(old),canonical(new))
        self.assertEqual(new.findall("uses-permission"),[])
    def test_reject_duplicate_or_missing_application(self):
        for data in (patch(MANIFEST),b'<manifest/>',
                     MANIFEST.replace(b'  </application>',b'</activity></application>')):
            with self.assertRaises((ValueError,ET.ParseError)):patch(data)


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        self.raw="1,0,0,2280,1080,0,0,2280,1014"
        self.row={"snapshot":self.raw,"viewport":[0,0,1520,720],
                  "safe":[0,0,1520,1006/1.5],"hud":[8,8,1504,662],
                  "controls":{"end_turn_button":[1300,590,180,65],
                              "menu_button":[1360,12,100,48],
                              "objective_button":[1220,12,100,48],
                              "camera_0":[12,180,50,50]}}
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.receipt={"status":"PASS","schema":7,"original_pid":"3909","cold_pid":"5785"}
        (self.root/"pending-order-receipt.json").write_text(json.dumps(self.receipt))
        self.action=[2100,940]
        self.bars={"actions":{"end_initial":{"dispatch":{"bars":{"navigationBars":{"rect":[0,1014,2280,1080]}}}}}}

    def run_audit(self, rows=None, native=None, action=None):
        rows=rows if rows is not None else {"3909":[self.row],"5785":[self.row]}
        native=native if native is not None else {"3909":[self.raw],"5785":[self.raw]}
        log=[]
        for pid,samples in native.items():
            for raw in samples:log.append(f"I/TARVOKA_SAFE_INSETS( {pid}): {raw}")
        for pid,samples in rows.items():
            for sample in samples:log.append(f"I/godot ( {pid}): TARVOKA_SAFE_HUD "+json.dumps(sample))
        (self.root/"final-logcat.txt").write_text("\n".join(log)+"\n")
        (self.root/"end_initial-tap.json").write_text(json.dumps({"physical":self.action if action is None else action}))
        return audit(self.root,self.bars)

    def test_positive(self):
        report=self.run_audit()
        self.assertEqual(report["native_layout_receipts"],2)
        self.assertAlmostEqual(report["minimum_control_distance_to_navigation_px"],31.5)
        self.assertFalse(report["physical_arm64_certified"])
        self.assertFalse(report["production_approved"])

    def test_center_inside_but_button_overlaps_bar(self):
        altered=copy.deepcopy(self.row)
        altered["controls"]["end_turn_button"]=[1300,630,180,70]
        with self.assertRaisesRegex(ValueError,"Control overlaps safe area"):
            self.run_audit(rows={"3909":[altered],"5785":[self.row]},action=[2100,997])

    def test_missing_or_foreign_pid(self):
        for rows,native in (
            ({"3909":[self.row]},{"3909":[self.raw]}),
            ({"3909":[self.row],"5785":[self.row]},{"3909":[self.raw],"9999":[self.raw]}),
        ):
            with self.assertRaisesRegex(ValueError,"Missing exact"):
                self.run_audit(rows=rows,native=native)
        with self.assertRaisesRegex(ValueError,"not bound"):
            self.run_audit(native={"3909":["1,0,0,2280,1080,0,0,2280,1000"],"5785":[self.raw]})

    def test_double_inset_and_wrong_bar(self):
        altered=copy.deepcopy(self.row)
        altered["safe"][3]-=44
        with self.assertRaisesRegex(ValueError,"Projected safe area mismatch"):
            self.run_audit(rows={"3909":[altered],"5785":[self.row]})
        altered=copy.deepcopy(self.row)
        altered["snapshot"]="1,0,0,2280,1080,0,0,2280,1080"
        with self.assertRaisesRegex(ValueError,"Native safe area overlaps"):
            self.run_audit(rows={"3909":[altered],"5785":[self.row]},
                           native={"3909":[altered["snapshot"]],"5785":[self.raw]})

    def test_already_fitted_surface(self):
        raw="1,0,0,2280,1014,0,0,2280,1014"
        row=copy.deepcopy(self.row)
        row["snapshot"]=raw
        row["safe"]=[0,0,1520,720]
        row["hud"]=[8,8,1504,704]
        report=self.run_audit(rows={"3909":[row],"5785":[row]},native={"3909":[raw],"5785":[raw]},action=[2100,880])
        self.assertEqual(report["native_layout_receipts"],2)

    def test_wrong_touch_or_small_target(self):
        with self.assertRaisesRegex(ValueError,"touch outside"):
            self.run_audit(action=[10,10])
        altered=copy.deepcopy(self.row)
        altered["controls"]["menu_button"][2]=20
        with self.assertRaisesRegex(ValueError,"below 44"):
            self.run_audit(rows={"3909":[altered],"5785":[self.row]})

    def test_snapshot_format(self):
        self.assertEqual(parse_snapshot(self.raw),([0,0,2280,1080],[0,0,2280,1014]))
        for raw in ("",self.raw.replace("1,","2,",1),self.raw+",0",
                    "1,0,0,0,1080,0,0,2280,1014","1,0,0,2280,1080,0,0,228000,1014"):
            with self.assertRaises(ValueError):parse_snapshot(raw)
        self.assertEqual(logical_to_physical([0,0,1520,720],[0,0,1520,720],[20,30,2300,1110]),
                         [20,30,2300,1110])


if __name__=="__main__":unittest.main(verbosity=2)
