#!/usr/bin/env python3
"""Run every mobile integration suite in an independent certified QA profile."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
from dataclasses import dataclass


@dataclass(frozen=True)
class Case:
    name: str
    receipts: tuple
    renderer: str = "headless"
    timeout: int = 150

    @property
    def script(self):
        return "tests/" + self.name + ".gd"


def headless(name, *receipts):
    return Case(name, receipts)


def graphical(name, receipt):
    return Case(name, (receipt,), "gl_compatibility", 240)


CASES = (
    headless("test_mobile_safe_no_adapter", "PASS absent native adapter preserves original Home Command and HUD geometry, Back and battle authority"),
    headless("test_mobile_safe_cached_transitions", "PASS cached safe bounds transfer across Home Command and both exit dialogs; Back cancels stale consent and preserves battle"),
    headless("test_mobile_safe_viewport_rebase", "PASS proportional logical resize, orientation and stale surface aspect rejection", "PASS real HUD viewport resize recovers native measurements without changing battle or saves"),
    headless("test_mobile_safe_hud_resize", "PASS safe HUD parent growth shrink translation and recovery retain bounded actual allocation", "PASS safe HUD invalid resize rejection and explicit clear cancel stale deferred layout"),
    headless("test_mobile_safe_hud_geometry", "PASS Main real compact HUD safe rectangle with board margins and unchanged battle"),
    headless("test_mobile_safe_menu_content", "PASS real safe menu transitions retain exactly one opaque screen", "PASS stable viewport margins ignore all six transient root allocations"),
    headless("test_mobile_safe_menu_command_composition", "PASS composed Home and Command safe areas retain separate style owners, exclusive routes and unchanged battle", "PASS composed command and Home dialogs consume Back before navigation across three inset transitions"),
    headless("test_mobile_safe_command_content", "PASS safe command center four live tabs fit bottom and asymmetric cutout without changing battle or pending authority"),
    headless("test_mobile_safe_embedded_dialogs", "PASS fifth embedded Home exit dialog fits safe area and system Back cancels without quitting"),
    headless("test_mobile_safe_tactical_overlays", "PASS safe radar three tabs and scrim preserve map authority and restore legacy anchors", "PASS safe results panel retains terminal state, full scrim, idempotent remap and original geometry"),
    headless("test_mobile_safe_inspection_layout", "PASS live 3D inspection cards and camera shortcuts fit safe rect without resizing map or changing battle"),
    headless("test_official_brand_menus", "PASS Android Back routing: one deferred navigation, cancel-only modals, unchanged battle and save bytes"),
    headless("test_road_command_menu", "PASS system Back cancels actual production quote only; stale confirmation denied"),
    headless("test_mobile_menu_polish", "PASS mobile menu polish: compact home, authentic commander cards and adaptive faction dossier"),
    graphical("test_m08_confirmed_motion_v1", "PASS M08 confirmed motion: authoritative moves, one-way consumption, defeat, forged receipts and fog"),
    graphical("test_m08_live_map_v1", "PASS M08 live map: real player confirmation, cancel, movement, retirement continuity and detailed AI policy"),
    graphical("test_a04_shared_studio_tactical", "PASS A04 SHARED STUDIO AND TACTICAL FACTORY"),
    graphical("test_a04_confirmed_actions", "PASS A04 CONFIRMED PUBLIC ACTIONS AND LIVE MAP"),
)


def validate(project, cases):
    names = set()
    for c in cases:
        if not re.fullmatch(r"test_[a-z0-9_]+", c.name) or c.name in names:
            raise ValueError("Invalid or duplicate case: " + c.name)
        names.add(c.name)
        if c.renderer not in ("headless", "gl_compatibility") or not 1 <= c.timeout <= 600:
            raise ValueError("Invalid renderer or timeout: " + c.name)
        if not c.receipts or len(set(c.receipts)) != len(c.receipts) or any(
            not r.startswith("PASS ") or r != r.strip() or "\n" in r or "\r" in r for r in c.receipts
        ):
            raise ValueError("Invalid receipt requirements: " + c.name)
        if not (project / c.script).is_file():
            raise ValueError("Missing test: " + c.script)
    if not cases or not (project / "tools/run_isolated_godot_qa.py").is_file():
        raise ValueError("Missing matrix cases or isolated runner")


def command(project, godot, c):
    cmd = [sys.executable, str(project / "tools/run_isolated_godot_qa.py"),
           "--project", str(project), "--godot", str(godot),
           "--timeout", str(c.timeout), "--renderer", c.renderer]
    for receipt in c.receipts:
        cmd.extend(("--require-receipt", c.script, receipt))
    cmd.append(c.script)
    if c.renderer == "gl_compatibility":
        screen = "1280x720x24" if c.name.startswith("test_a04_") else "1280x960x24"
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 " + screen,
               "env", "LIBGL_ALWAYS_SOFTWARE=1", *cmd]
    return cmd


def write_receipt(output, result):
    temporary = output / ".matrix.json.tmp"
    temporary.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    os.replace(temporary, output / "matrix.json")


def run(project, godot, output, cases=CASES):
    project = Path(project).resolve(strict=True)
    output = Path(output).absolute()
    cases = tuple(cases)
    validate(project, cases)
    output.mkdir(parents=True, exist_ok=False)
    result = {"complete": False, "expected": len(cases), "cases": []}
    write_receipt(output, result)
    for c in cases:
        log = output / (c.name + ".log")
        code = None
        status = "failed"
        reason = "runner did not complete"
        with log.open("xb") as stream:
            try:
                proc = subprocess.Popen(command(project, godot, c), cwd=project,
                                        stdout=stream, stderr=subprocess.STDOUT,
                                        start_new_session=True)
                try:
                    code = proc.wait(timeout=2*c.timeout+30)
                except subprocess.TimeoutExpired:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    code = proc.wait()
                    reason = "outer timeout"
                else:
                    reason = "runner exit " + str(code)
            except OSError as error:
                reason = "launch error: " + str(error)
        raw = log.read_bytes()
        content = raw.decode("utf-8", errors="replace")
        # The runner checks exact test stdout (not probe/stderr). For graphics,
        # retain the original workflow's additional strict engine error gate.
        if code == 0 and reason == "runner exit 0":
            missing = set(c.receipts) - set(content.splitlines())
            if missing:
                reason = "missing receipt in retained log"
            elif "PASS isolated QA profile probe" not in content.splitlines():
                reason = "missing isolation probe receipt"
            elif re.search(r"SCRIPT ERROR:|Assertion failed|Parse Error:", content, re.I):
                reason = "script failure in log"
            elif c.renderer == "gl_compatibility" and re.search(r"ERROR:", content):
                reason = "graphics engine error in log"
            else:
                status, reason = "passed", "exact receipts and isolated runner passed"
        row = {"name": c.name, "renderer": c.renderer, "status": status,
               "reason": reason, "exit_code": code, "log": log.name,
               "log_sha256": hashlib.sha256(raw).hexdigest()}
        result["cases"].append(row)
        write_receipt(output, result)
        print(f"{status.upper()} {c.name}: {reason}", flush=True)
    result["complete"] = True
    result["passed"] = sum(c["status"] == "passed" for c in result["cases"])
    result["failed"] = len(cases) - result["passed"]
    write_receipt(output, result)
    return 1 if result["failed"] else 0


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project", type=Path, required=True)
    p.add_argument("--godot", required=True)
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    return run(args.project, args.godot, args.out)


if __name__ == "__main__":
    sys.exit(main())
