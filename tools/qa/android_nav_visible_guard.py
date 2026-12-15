"""Fail-closed API36 experiment: real visible navigation, no obstructed test input."""
import argparse
import hashlib
import json
import re
from pathlib import Path
import unittest

MODES = {"statusBars": False, "navigationBars": True}
PHASES = ("before", "dispatch", "after")
POINTS = ("home", "end_initial", "select_a", "preview_a", "cancel_a",
          "restage_a", "confirm_a", "select_b", "preview_b", "home_cold",
          "unselected_b_dest", "select_b_cold", "restage_b", "confirm_b")
SWIPE = (2240, 540, 1940, 540, 450)
MARGIN = 8


def require(ok, message):
    if not ok:
        raise ValueError(message)


def bars(dump):
    result = {}
    for bar, visible in MODES.items():
        pattern = (r"type=" + bar +
                   r"\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)")
        rows = set(re.findall(pattern, dump))
        require(len(rows) == 1, "Missing or ambiguous " + bar)
        l,t,r,b,actual,side = next(iter(rows))
        rect = tuple(map(int, (l,t,r,b)))
        require(actual == str(visible).lower(), "Unexpected " + bar + " visibility")
        if visible:
            require(side == "BOTTOM" and rect[0] == 0 and rect[2:] == (2280,1080) and
                    960 <= rect[1] < 1080, "Unexpected visible navigation geometry")
        else:
            require(side == "TOP", "Unexpected status bar side")
        result[bar] = {"visible": visible, "rect": list(rect), "side": side}
    return result


def check(dump, action):
    result = bars(dump)
    top = result["navigationBars"]["rect"][1]
    if action.get("method") == "SYSTEM_EDGE_SWIPE":
        require(action.get("name") == "cancel_a" and action.get("swipe") == list(SWIPE)
                and action.get("physical") is None, "Unexpected edge action")
        points = ((SWIPE[0],SWIPE[1]),(SWIPE[2],SWIPE[3]))
    else:
        p = action.get("physical")
        require(isinstance(p,list) and len(p)==2 and all(type(x) is int for x in p),
                "Missing physical action point")
        points = (p,)
    require(all(MARGIN <= x <= 2280-MARGIN and MARGIN <= y <= top-MARGIN for x,y in points),
            "Action intersects visible system bar or lacks safe margin")
    return result


def replay(root):
    """Independently read all original focus files and physical action receipts."""
    root = Path(root)
    receipt = json.loads((root/"pending-order-receipt.json").read_text())
    require(receipt["schema"] == 7 and receipt["status"] == "PASS" and
            receipt["edge_callback_count"] == 1 and receipt["physical_phone"] is False,
            "Missing original pending-order runtime approval")
    records = {}
    for name in POINTS:
        action = json.loads((root/(name+"-tap.json")).read_text())
        require(action["name"] == name, "Wrong action")
        phases = {}
        for phase in PHASES:
            path = root/f"focus-tap-{name}-{phase}.json"
            data = path.read_bytes()
            focus = json.loads(data)
            require(focus["pid"] == action["pid"], "Focus PID mismatch")
            observed = check(focus["windows"], action)
            phases[phase] = {"sha256": hashlib.sha256(data).hexdigest(), "bars": observed}
        require(all(row["bars"] == phases["dispatch"]["bars"] for row in phases.values()),
                "Bar geometry changed across action")
        records[name] = phases
    return {"schema":1, "scope":"api36_game_navigation_visibility_only",
            "actions":records,"verified_phases":len(records)*len(PHASES),
            "apk_sha256":receipt["apk_sha256"],"hardware_certified":False,
            "production_approved":False,"full_ui_safe_area_certified":False}


def fixture(status="false",nav="true",top=1014):
    return (f"InsetsSource type=statusBars frame=[0,0][2280,66] visible={status} sideHint=TOP\n"
            f"InsetsSource type=navigationBars frame=[0,{top}][2280,1080] visible={nav} sideHint=BOTTOM\n")


class Tests(unittest.TestCase):
    def test_visible(self):
        self.assertEqual(check(fixture(), {"physical":[2106,1003]})["navigationBars"]["rect"],[0,1014,2280,1080])
    def test_edge(self):
        check(fixture(),{"name":"cancel_a","method":"SYSTEM_EDGE_SWIPE","physical":None,"swipe":list(SWIPE)})
    def test_hidden(self):
        with self.assertRaises(ValueError): check(fixture(nav="false"),{"physical":[100,500]})
    def test_status_visible(self):
        with self.assertRaises(ValueError): check(fixture(status="true"),{"physical":[100,500]})
    def test_overlap(self):
        for y in (1007,1014,1050):
            with self.assertRaises(ValueError): check(fixture(),{"physical":[100,y]})
    def test_ambiguous(self):
        with self.assertRaises(ValueError): bars(fixture()+fixture(top=1000))
    def test_wrong_edge(self):
        with self.assertRaises(ValueError): check(fixture(),{"name":"cancel_a","method":"SYSTEM_EDGE_SWIPE","physical":None,"swipe":[40,540,340,540,450]})
    def test_missing(self):
        with self.assertRaises(ValueError): bars("")
    def test_duplicate_identical(self):
        self.assertEqual(bars(fixture()*2),bars(fixture()))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test",action="store_true")
    parser.add_argument("--replay",type=Path)
    args = parser.parse_args()
    if args.self_test:
        suite=unittest.defaultTestLoader.loadTestsFromTestCase(Tests)
        raise SystemExit(0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1)
    if not args.replay:
        parser.error("--replay or --self-test required")
    print(json.dumps(replay(args.replay),indent=2))
