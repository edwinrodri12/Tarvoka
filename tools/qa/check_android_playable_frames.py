#!/usr/bin/env python3
"""Check observable Android startup frames, not art quality or gameplay."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageStat

STAGES = ("launch", "resume", "relaunch")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def inspect(path):
    with Image.open(path) as image:
        require(image.format == "PNG", "Expected PNG capture: " + path.name)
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


def check_frames(directory):
    frames = {stage: inspect(directory / (stage + ".png")) for stage in STAGES}
    sizes = {(row["width"], row["height"]) for row in frames.values()}
    require(len(sizes) == 1, "Unexpected viewport change during lifecycle")
    return {"schema": 1, "status": "PASS", "frames": frames,
            "scope": "nonblank landscape Android surface only; not visual approval or gameplay QA",
            "physical_phone": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    report = args.directory / "frame-receipt.json"
    report.unlink(missing_ok=True)
    try:
        receipt = check_frames(args.directory)
        report.write_text(json.dumps(receipt, indent=2) + "\n")
    except (OSError, ValueError, RuntimeError) as error:
        parser.exit(1, "Android frame evidence failed: " + str(error) + "\n")
    print("PASS Android playable frames: launch, resume, relaunch, nonblank landscape")


if __name__ == "__main__":
    main()
