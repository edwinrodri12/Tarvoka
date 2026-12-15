#!/usr/bin/env python3
"""Strict combined A06/A08/M08/A04 native QA plan; no auto-install or publishing.

Run from the exact committed staging checkout on Linux under an existing
Xvfb/GL display with Godot 4.3, Node and Pillow available. The --plan option
is non-executing. Native failure is never treated as a successful receipt.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from run_isolated_godot_qa import run
from a06_qa_matrix import execute_matrix, ENGINE_ERROR

ROOT = Path(__file__).resolve().parents[1]
SUITES = [
  [
    "tests/test_a06_transport.gd",
    "PASS A06 TRANSPORT: 27 variants, closed meshes, actual shared Studio and 14 renders"
  ],
  [
    "tests/test_a06_a08_shared_staging.gd",
    "PASS A06/A08/A04 SHARED STAGING 20 live selector transitions"
  ],
  [
    "tests/test_a06_tactical_representation.gd",
    "PASS A06 TACTICAL REPRESENTATION: fleet, 2 fog viewers, unarmed role and committed air movement"
  ],
  [
    "tests/test_a06_tactical_batch.gd",
    "PASS A06 TACTICAL BATCH: 18 variants, geometry parity, isolated materials, animated channels and bounded cache"
  ],
  [
    "tests/test_a06_battle_receipts.gd",
    "PASS A06 COMMITTED RECEIPTS: board move, engine impact and defeat, observer policy, single-use wreck lifecycle"
  ],
  [
    "tests/test_a06_live_map.gd",
    "PASS A06 LIVE MAP: confirmed player flight, six AI defeat modes, two AI flight modes, raster and wreck continuity"
  ],
  [
    "tests/test_a08_production.gd",
    "PASS A08 PRODUCTION DEFAULT, 27 VARIANTS AND LIVE CATALOG"
  ],
  [
    "tests/test_m08_tactical_model_v1.gd",
    "PASS M08 tactical map: dedicated role, fleet LOD, HP, faction, fog and read-only state"
  ],
  [
    "tests/test_m08_confirmed_motion_v1.gd",
    "PASS M08 confirmed motion: authoritative moves, one-way consumption, defeat, forged receipts and fog"
  ],
  [
    "tests/test_m08_live_map_v1.gd",
    "PASS M08 live map: real player confirmation, cancel, movement, retirement continuity and detailed AI policy"
  ],
  [
    "tests/test_a06_m08_mixed_board.gd",
    "PASS A06/M08 MIXED BOARD: shared air and surface cell, independent LOD and simultaneous public motion"
  ],
  [
    "tests/test_a04_shared_studio_tactical.gd",
    "PASS A04 SHARED STUDIO AND TACTICAL FACTORY"
  ],
  [
    "tests/test_a04_confirmed_actions.gd",
    "PASS A04 CONFIRMED PUBLIC ACTIONS AND LIVE MAP"
  ]
]
OUT = ROOT / "build/qa/a06-combined"
SOURCE_PATHS = [
    "scripts/ui/A06TransportHelicopterV1.gd",
    "scripts/ui/A06TacticalBatch.gd",
    "scripts/ui/A06BattleMotion.gd",
    "scripts/ui/A06BattleReceipts.gd",
    "scripts/ui/UnitModels3D.gd",
    "scripts/ui/BastionStudioAdapter.gd",
    "scripts/ui/BattleTerrain3D.gd",
    "scripts/ui/Battle3DMapView.gd",
    "scripts/ui/A08ProductionArt.gd",
    "scripts/ui/A08BomberV1.gd",
    "scripts/ui/M08SurfaceDroneV1.gd",
    "scripts/ui/M08BattleMotionV1.gd",
    "scripts/ui/M08BattleReceiptsV1.gd",
    "scripts/ui/A04CombatDroneV1.gd",
    "scripts/ui/A04BattleActionsV1.gd",
    "scripts/ui/A04InspectionPlaybackV1.gd",
    "tools/test_a06_mechanical_contract.cjs",
    "tools/review_a08_production.py",
    "tools/run_isolated_godot_qa.py",
    "tools/run_a06_combined_qa.py",
    "tools/a06_qa_matrix.py",
    "tools/test_a06_qa_matrix.py",
] + [p for p, _ in SUITES]


def hashes():
    return {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest()
            for p in SOURCE_PATHS}


def command(args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)


def verify_a06_rasters(expected):
    from PIL import Image
    folder = ROOT / "build/qa/a06-transport"
    receipt = json.loads((folder / "receipt.json").read_text())
    if receipt.get("source_commit") != expected or receipt.get("failures") != 0:
        raise ValueError("A06 native receipt is not the exact successful run")
    if [(v["lod"], v["faction"]) for v in receipt["variants"]] != [
        (lod, f) for lod in (6, 8, 13) for f in range(-1, 8)
    ]:
        raise ValueError("Incomplete A06 matrix")
    if set(receipt["frames"]) != {"front", "rear", "left", "right", "top", "bottom", "three_quarter", "repaired"}:
        raise ValueError("Incomplete A06 angle evidence")
    if set(receipt["poses"]) != {"load_d0", "move_d0", "impact_d1", "idle_d2", "idle_d3", "destroy_d4"}:
        raise ValueError("Incomplete A06 pose evidence")
    digests = {}
    for tag, meta in {**receipt["frames"], **receipt["poses"]}.items():
        with Image.open(folder / (tag + ".png")) as raw:
            image = raw.convert("RGBA")
            if image.size != (meta["width"], meta["height"]) or min(image.size) <= 100 or len(image.getcolors(image.width * image.height)) <= 32:
                raise ValueError("Invalid A06 framebuffer " + tag)
            digests[tag] = hashlib.sha256(image.tobytes()).hexdigest()
    if digests["three_quarter"] != digests["repaired"] or len(set(digests.values())) < 12:
        raise ValueError("A06 strict repair or distinct-frames gate failed")
    return digests


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--source", help="Exact 40-character checkout commit SHA")
    parser.add_argument("--plan", action="store_true", help="Show the plan; execute no engine or Git commands")
    args = parser.parse_args()
    if args.plan:
        print(json.dumps({"executed": False, "suites": SUITES, "sources": SOURCE_PATHS,
                          "raster_gates": ["A06 exact repair", "A08 strict 7-angle RGBA"]}, indent=2))
        return 0
    try:
        OUT.mkdir(parents=True, exist_ok=True)
        final_receipt = OUT / "receipt.json"
        final_receipt.unlink(missing_ok=True)
        (OUT / "matrix.json").unlink(missing_ok=True)
        if not args.source or not re.fullmatch(r"[0-9a-f]{40}", args.source):
            raise ValueError("An exact --source commit is required")
        actual = command(["git", "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        if actual != args.source:
            raise ValueError("Checkout SHA differs from the requested source")
        if command(["git", "status", "--porcelain", "--untracked-files=no"], capture_output=True, text=True).stdout.strip():
            raise ValueError("Tracked checkout must be clean")
        godot = shutil.which(args.godot)
        node = shutil.which("node")
        if not godot or not node or not os.environ.get("DISPLAY"):
            raise ValueError("Godot, Node and an existing Xvfb/GL display are required")
        version = command([godot, "--version"], capture_output=True, text=True).stdout.strip()
        if not version.startswith("4.3.stable."):
            raise ValueError("Expected Godot 4.3 stable, got " + version)
        before = hashes()
        # Clean only known generated evidence, never repository resources.
        for folder in ("a06-transport", "a06-live", "a08-production", "m08-tactical", "m08-live", "a04-v1"):
            p = ROOT / "build/qa" / folder
            if p.exists():
                shutil.rmtree(p)
        env = dict(os.environ, TARVOKA_QA_SOURCE=actual, LIBGL_ALWAYS_SOFTWARE="1")
        mechanical = command([node, "tools/test_a06_mechanical_contract.cjs"], capture_output=True, text=True, env=env)
        (OUT / "mechanical.json").write_text(mechanical.stdout)
        imported = subprocess.run([godot, "--headless", "--editor", "--path", str(ROOT), "--import", "--quit"],
                           cwd=ROOT,
                           capture_output=True, text=True, env=env, timeout=600, check=False)
        log = imported.stdout + "\n" + imported.stderr
        (OUT / "import.log").write_text(log)
        if imported.returncode or ENGINE_ERROR.search(log):
            raise ValueError("Godot import failed")
        def invoke(path, receipt):
            return run(ROOT, godot, [path], timeout=600, base_env=env,
                       renderer="gl_compatibility", requirements=[(path, receipt)])
        results = execute_matrix(SUITES, invoke, OUT / "logs")
        raster_results = {}
        a06 = {}
        for label in ("a06", "a08"):
            try:
                if label == "a06":
                    a06 = verify_a06_rasters(actual)
                else:
                    audit = subprocess.run([sys.executable, "tools/review_a08_production.py"],
                                           cwd=ROOT, env=env, capture_output=True, text=True)
                    (OUT / "a08-raster.log").write_text(audit.stdout + "\n" + audit.stderr)
                    if audit.returncode:
                        raise ValueError("A08 strict raster gate failed")
                raster_results[label] = {"passed": True}
            except (ValueError, OSError, KeyError, AssertionError) as error:
                raster_results[label] = {"passed": False, "error": str(error)}
        (OUT / "matrix.json").write_text(json.dumps({"source_commit": actual,
            "engine": version, "suites": results, "raster_gates": raster_results}, indent=2)+"\n")
        if not all(r["passed"] for r in results) or not all(r["passed"] for r in raster_results.values()):
            raise ValueError("One or more native suites or strict raster gates failed; see matrix.json")
        if hashes() != before or command(["git", "status", "--porcelain", "--untracked-files=no"],
                                         capture_output=True, text=True).stdout.strip():
            raise ValueError("Source changed during QA")
        final_receipt.write_text(json.dumps({"source_commit": actual, "engine": version,
            "source_sha256": before, "a06_raster": a06, "suites": SUITES,
            "status": "native_pass"}, indent=2) + "\n")
        print("PASS A06/A08/M08/A04 COMBINED NATIVE: thirteen suites and both strict raster gates")
        return 0
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as exc:
        print("Combined QA failed: " + str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
