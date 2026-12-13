"""Bounded visual navigation check, not OCR or a gameplay assertion."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import time

from PIL import Image, ImageChops
from check_android_playable_frames import QA_VIEWPORT, adb_capture, adb_pid, inspect


def require(ok, message):
    if not ok:
        raise ValueError(message)


def difference_fraction(reference, candidate):
    with Image.open(reference) as a, Image.open(candidate) as b:
        require(a.size == b.size, "Unexpected navigation viewport")
        diff = ImageChops.difference(a.convert("RGB").resize((160, 90), Image.Resampling.BOX),
                                    b.convert("RGB").resize((160, 90), Image.Resampling.BOX))
    return sum(max(pixel) >= 24 for pixel in diff.getdata()) / (160 * 90)


def wait_view(directory, name, reference, expected_pid, capture, current_pid,
              sleep=time.sleep, monotonic=time.monotonic, timeout=45, interval=3, expected_size=None):
    require(name in ("settings", "return"), "Unknown navigation target")
    require(timeout > 0 and interval > 0, "Invalid navigation bounds")
    inspect(reference, expected_size)
    result = directory / (name + ".png")
    result.unlink(missing_ok=True)
    rows, streak = [], 0
    start = monotonic()
    try:
        for attempt in range(1, int(timeout / interval) + 2):
            if monotonic() - start > timeout:
                break
            require(current_pid() == expected_pid, "Process changed before navigation capture")
            path = directory / f"{name}-attempt-{attempt:02d}.png"
            capture(path)
            require(current_pid() == expected_pid, "Process changed during navigation capture")
            row = {"file": path.name, "elapsed_seconds": round(monotonic() - start, 3),
                   "pid": expected_pid, "capture_sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
            try:
                evidence = inspect(path, expected_size)
                fraction = difference_fraction(reference, path)
                matches = fraction >= 0.20 if name == "settings" else fraction <= 0.08
                streak = streak + 1 if matches else 0
                row.update(status="MATCH" if matches else "REJECT", fraction=round(fraction, 4),
                           evidence=evidence, consecutive=streak)
            except (OSError, ValueError, RuntimeError) as error:
                streak = 0
                row.update(status="REJECT", reason=str(error), consecutive=0)
            rows.append(row)
            if streak >= 2 and monotonic() - start <= timeout:
                shutil.copyfile(path, result)
                print(f"PASS Android navigation {name}: two matching frames, delta {fraction:.4f}")
                return
            if monotonic() - start >= timeout:
                break
            sleep(min(interval, max(0, timeout - (monotonic() - start))))
        raise ValueError("Navigation target did not render: " + name)
    finally:
        (directory / (name + "-trace.json")).write_text(json.dumps({
            "stage": name, "status": "PASS" if result.exists() else "FAIL",
            "samples": rows, "expected_pid": expected_pid,
            "scope": "visual transition only; settings identity requires reviewing the capture"
        }, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("reference", type=Path)
    parser.add_argument("name", choices=("home", "settings", "return"))
    parser.add_argument("package")
    parser.add_argument("pid")
    args = parser.parse_args()
    try:
        if args.name == "home":
            image = args.directory / "resume.png"
            inspect(image, QA_VIEWPORT)
            require(difference_fraction(args.reference, image) <= 0.08, "Recovered frame does not match initial menu")
            with Image.open(image) as im:
                require(im.size == (2280, 1080), "Tap coordinates require 2280x1080 pinned emulator")
            require(adb_pid(args.package) == args.pid, "Process changed before home interaction")
        else:
            wait_view(args.directory, args.name, args.reference, args.pid, adb_capture,
                      lambda: adb_pid(args.package), expected_size=QA_VIEWPORT)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        parser.exit(1, "Android navigation evidence failed: " + str(error) + "\n")


if __name__ == "__main__":
    main()
