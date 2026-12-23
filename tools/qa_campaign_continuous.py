#!/usr/bin/env python3
"""C01-C50 in one disposable Linux profile, then restart and verify every gate."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from run_isolated_godot_qa import (
    PROBE, RECEIPT, SCRIPT_FAILURE, execute, isolated_environment, output, timeout_output,
)

PROJECT = Path(__file__).resolve().parents[1]
PLAY = "tests/test_playable_campaign_operations.gd"
RELOAD = "tests/test_campaign_continuous.gd"
STEPS = (
    (PROBE, {RECEIPT}),
    (PLAY, {"PASS playable operations: consecutive gates, support input, resume and archives",
            "PASS C50 radio history shows the delivered ending and preserves the archived mission",
            *(f"PASS scene C{i}" for i in range(30, 51))}),
    (RELOAD, {"PASS campaign cold restart C01-C50, C24 loss, C50 armistice, 50 selector requests"}),
)


def campaign_files(profile):
    return {p: p.read_bytes() for p in (profile / "data").rglob("tarvoka_campaign_*") if p.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--timeout", type=int, default=360, help="seconds per process")
    parser.add_argument("--renderer", choices=("headless", "gl_compatibility"), default="headless")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot or args.timeout <= 0:
        parser.error("Provide a Godot 4.3 executable and a positive timeout")
    with tempfile.TemporaryDirectory(prefix="tarvoka-campaign-") as tmp:
        profile = Path(tmp).resolve()
        env = isolated_environment(profile, os.environ)
        env.pop("TARVOKA_OPERATION_RENDER_DIR", None)
        for script, receipts in STEPS:
            renderer = "headless" if script == PROBE else args.renderer
            try:
                result = execute(str(Path(godot).absolute()), PROJECT, script, env, args.timeout, renderer)
            except subprocess.TimeoutExpired as exc:
                timeout_output(exc, script)
                raise SystemExit(f"Timeout in {script}") from exc
            log = output(result)
            missing = receipts - set(result.stdout.splitlines())
            if result.returncode or missing or SCRIPT_FAILURE.search(log) or "ERROR:" in log:
                raise SystemExit(f"Failed {script}, exit {result.returncode}, missing {sorted(missing)}")
            if script == PLAY:
                saved = campaign_files(profile)
                if sum(p.name.endswith("_completed_v1.json") for p in saved) != 50:
                    raise SystemExit("Expected 50 distinct campaign archives")
        if campaign_files(profile) != saved:
            raise SystemExit("Restart changed campaign files")
        print("PASS 50 archives and unchanged campaign files after restart")


if __name__ == "__main__":
    main()
