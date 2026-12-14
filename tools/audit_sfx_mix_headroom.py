#!/usr/bin/env python3
"""Verify actual Godot Master stereo float captures. Diagnose, do not bless clipping."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

WINDOWS = {
    "idle": (0, 100, True),
    "single_tank": (1, 100, False),
    "eight_explosion_default": (8, 80, False),
    "eight_explosion_max": (8, 100, False),
    "eight_tank_max": (8, 100, False),
    "eight_cannon_max_request": (8, 100, False),
    "two_pools_tank": (16, 100, False),
    "staggered_explosion": (8, 100, False),
    "mixed_with_rain": (8, 100, False),
    "muted": (0, 0, True),
    "restored_idle": (0, 100, True),
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def audit(root):
    report = json.loads((root / "headroom.json").read_text())
    require(report.get("schema") == 1 and report.get("failures") == 0, "native diagnostic failed")
    rows = report["windows"]
    require([r["name"] for r in rows] == list(WINDOWS), "window inventory/order differs")
    require({p.name for p in root.glob("headroom_*.f32le")} ==
            {"headroom_" + n + ".f32le" for n in WINDOWS}, "raw capture inventory differs")
    results = []
    for r in rows:
        name = r["name"]
        require((r["requested_voices"], r["effects_percent"], r["quiet"]) == WINDOWS[name], "wrong scenario " + name)
        raw = (root / ("headroom_" + name + ".f32le")).read_bytes()
        rate = r["rate"]
        count = r["frames"]
        require(type(count) is int and 22050 <= rate <= 192000 and
                int(rate * (0.45 if r["quiet"] else 1.8) * 0.65) <= count <= rate * 4 and
                len(raw) == count * 8, "invalid native capture size " + name)
        data = list(struct.iter_unpack("<ff", raw))
        require(all(math.isfinite(v) for pair in data for v in pair), "nonfinite native samples " + name)
        peaks = [max(abs(l), abs(r)) for l, r in data]
        peak = max(peaks)
        rms = math.sqrt(math.fsum(v*v for pair in data for v in pair)/(2*count))
        over = sum(p > 1 for p in peaks)
        near = sum(p >= 0.999 for p in peaks)
        require(math.isclose(peak, r["peak"], rel_tol=1e-6, abs_tol=1e-8)
                and math.isclose(rms, r["rms"], rel_tol=1e-6, abs_tol=1e-8)
                and over == r["overrange_frames"] and near == r["near_fullscale_frames"],
                "native summary mismatch " + name)
        if r["quiet"]:
            require(peak <= 0.0001, "actual mute/idle not quiet " + name)
        else:
            require(peak >= 0.01 and rms >= 0.0003, "no actual signal " + name)
        results.append(dict(r, sha256=hashlib.sha256(raw).hexdigest(),
                            peak_dbfs=20*math.log10(peak) if peak else None))
    return {"status":"PASS_CAPTURE_INTEGRITY", "scope":"native float Master capture; not physical speaker; near-fullscale is diagnostic",
            "windows":results, "overrange_scenarios":[r["name"] for r in results if r["overrange_frames"]],
            "near_fullscale_scenarios":[r["name"] for r in results if r["near_fullscale_frames"]]}


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("root", type=Path)
    p.add_argument("--require-headroom", action="store_true", help="fail if actual float peak exceeds 0.90 FS")
    args = p.parse_args()
    result = audit(args.root)
    out = args.root / "headroom-independent.json"
    with out.open("x") as f:
        json.dump(result, f, indent=2)
        f.write("\n")
    if args.require_headroom:
        require(not result["overrange_scenarios"] and not result["near_fullscale_scenarios"] and all(r["peak"] <= 0.90 for r in result["windows"]), "actual master capture exceeds reserved headroom")
    print("PASS native float capture integrity:", len(result["windows"]), "windows;",
          "overrange:", result["overrange_scenarios"], "near full scale:", result["near_fullscale_scenarios"])
