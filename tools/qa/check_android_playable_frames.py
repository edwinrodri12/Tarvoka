#!/usr/bin/env python3
"""Check observable Android startup frames, not art quality or gameplay."""
import argparse
import hashlib
import json
import shutil
import subprocess
import time
from pathlib import Path
from PIL import Image, ImageStat

STAGES = ("launch", "resume", "relaunch")
QA_VIEWPORT = (2280, 1080)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def inspect(path, expected_size=None):
    with Image.open(path) as image:
        require(image.format == "PNG", "Expected PNG capture: " + path.name)
        require(expected_size is None or image.size == expected_size,
                "Unexpected pinned QA viewport: " + path.name)
        rgb = image.convert("RGB")
    width, height = rgb.size
    require(width > height and width >= 640 and height >= 360,
            "Expected landscape viewport: " + path.name)
    sample = rgb.resize((80, 45), Image.Resampling.BOX)
    stats = ImageStat.Stat(sample.convert("L"))
    colors = len(sample.getcolors(80 * 45))
    # Tolerate dark UI but reject blank/frozen solid screens and a small
    # isolated icon on an otherwise flat surface.
    require(colors >= 24 and stats.stddev[0] >= 8.0,
            "Blank or nearly uniform startup frame: " + path.name)
    informative = 0
    edge_tiles = [0, 0]
    for row in range(3):
        for column in range(4):
            tile = sample.crop((column * 20, row * 15, (column + 1) * 20, (row + 1) * 15))
            if ImageStat.Stat(tile.convert("L")).stddev[0] >= 5.0:
                informative += 1
                if column in (0, 3):
                    edge_tiles[column // 3] += 1
    dark_pixels = sum(count for count, color in sample.getcolors(80 * 45) if max(color) < 8)
    black_fraction = dark_pixels / (80 * 45)
    # Main is a full landscape menu, not a centered splash or system prompt.
    # The first Android run had 69% black pixels and zero informative edge
    # tiles on resume while a centered OS confirmation still passed V1.
    require(informative >= 8 and min(edge_tiles) >= 2 and black_fraction <= 0.45,
            "Startup content missing at edges or mostly black: " + path.name)
    return {"sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "width": width, "height": height, "sample_colors": colors,
            "informative_tiles": informative, "edge_tiles": edge_tiles,
            "black_fraction": round(black_fraction, 4)}


def await_surface(directory, stage, expected_pid, capture, current_pid,
                  sleep=time.sleep, monotonic=time.monotonic,
                  timeout=120, interval=5, consecutive=2, expected_size=None):
    """Bounded evidence collection; never restart or accept splash/black frames."""
    require(stage in STAGES, "Unknown lifecycle stage")
    require(str(expected_pid).isdigit(), "Invalid expected PID")
    require(timeout > 0 and interval > 0 and consecutive >= 2,
            "Invalid readiness bounds")
    trace = directory / (stage + "-readiness.json")
    accepted = directory / (stage + ".png")
    accepted.unlink(missing_ok=True)
    start = monotonic()
    records = []
    streak = 0
    previous_size = None
    # Bound both elapsed time and number of attempts, including fake clocks.
    max_attempts = int(timeout / interval) + 1
    try:
        for attempt in range(1, max_attempts + 1):
            if monotonic() - start > timeout:
                break
            require(current_pid() == str(expected_pid), "Process changed during readiness: " + stage)
            path = directory / f"{stage}-attempt-{attempt:02d}.png"
            capture(path)
            require(current_pid() == str(expected_pid), "Process changed during capture: " + stage)
            elapsed = round(monotonic() - start, 3)
            row = {"attempt": attempt, "elapsed_seconds": elapsed, "file": path.name,
                   "pid": str(expected_pid), "capture_sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
            try:
                evidence = inspect(path, expected_size)
            except (OSError, ValueError, RuntimeError) as error:
                streak = 0
                previous_size = None
                row.update(status="REJECT", reason=str(error))
            else:
                size = (evidence["width"], evidence["height"])
                streak = streak + 1 if size == previous_size else 1
                previous_size = size
                row.update(status="READY", consecutive=streak, evidence=evidence)
            records.append(row)
            if streak >= consecutive and elapsed <= timeout:
                shutil.copyfile(path, accepted)
                print(f"PASS Android surface ready: {stage}; {attempt} attempts; {elapsed:.3f}s")
                return
            if elapsed >= timeout:
                break
            sleep(min(interval, max(0, timeout - (monotonic() - start))))
        raise ValueError("Surface did not become ready within bound: " + stage)
    finally:
        trace.write_text(json.dumps({"stage": stage, "expected_pid": str(expected_pid),
                                     "timeout_seconds": timeout, "interval_seconds": interval,
                                     "required_consecutive": consecutive,
                                     "status": "PASS" if accepted.exists() else "FAIL",
                                     "samples": records}, indent=2) + "\n")


def adb_capture(path):
    with path.open("wb") as output:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=output,
                       check=True, timeout=20)


def adb_pid(package):
    return subprocess.check_output(["adb", "shell", "pidof", package],
                                   text=True, timeout=10).strip()


def check_frames(directory, expected_size=None):
    frames = {stage: inspect(directory / (stage + ".png"), expected_size) for stage in STAGES}
    sizes = {(row["width"], row["height"]) for row in frames.values()}
    require(len(sizes) == 1, "Unexpected viewport change during lifecycle")
    return {"schema": 1, "status": "PASS", "frames": frames,
            "scope": "nonblank landscape Android surface only; not visual approval or gameplay QA",
            "physical_phone": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--wait-stage", choices=STAGES)
    parser.add_argument("--package")
    parser.add_argument("--pid")
    args = parser.parse_args()
    if args.wait_stage:
        if not args.package or not args.pid:
            parser.error("--wait-stage requires --package and --pid")
        try:
            await_surface(args.directory, args.wait_stage, args.pid, adb_capture,
                          lambda: adb_pid(args.package), expected_size=QA_VIEWPORT)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            parser.exit(1, "Android surface readiness failed: " + str(error) + "\n")
        return
    report = args.directory / "frame-receipt.json"
    report.unlink(missing_ok=True)
    try:
        receipt = check_frames(args.directory, QA_VIEWPORT)
        report.write_text(json.dumps(receipt, indent=2) + "\n")
    except (OSError, ValueError, RuntimeError) as error:
        parser.exit(1, "Android frame evidence failed: " + str(error) + "\n")
    print("PASS Android playable frames: launch, resume, relaunch, nonblank landscape")


if __name__ == "__main__":
    main()
