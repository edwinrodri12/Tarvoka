"""Compare rendered role tiles across every faction. Requires Pillow."""
from itertools import combinations
from pathlib import Path
import argparse
import re
from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-distinct", action="store_true",
                        help="Fail if even one palette has a near-duplicate pair")
    args = parser.parse_args()
    roles = []
    for module in ("UnitRoles", "ModernArsenal"):
        source = (ROOT / f"scripts/core/{module}.gd").read_text()
        order = source.split("static var ORDER := [", 1)[1].split("]", 1)[0]
        roles.extend(re.findall(r'"([a-z_]+)"', order))
    if len(set(roles)) != len(roles) or len(roles) != 32:
        raise ValueError("Review roster and tile order")
    counts = {pair: [] for pair in combinations(roles, 2)}
    for faction in range(8):
        with Image.open(ROOT / f"assets/catalog/faction_{faction}.png") as image:
            if image.size != (896, 768):
                raise ValueError("Review ModelCatalog3D layout")
            tiles = {}
            for i, role in enumerate(roles):
                x, y = i % 7 * 128, i // 7 * 128
                tile = image.crop((x, y, x+128, y+128)).convert("RGBA")
                if not tile.getbbox():
                    raise ValueError(role)
                tiles[role] = tile
            for a, b in counts:
                delta = ImageChops.difference(tiles[a], tiles[b])
                r, g, blue, alpha = delta.split()
                peaks = ImageChops.lighter(ImageChops.lighter(r, g), ImageChops.lighter(blue, alpha))
                counts[a, b].append((peaks.getextrema()[1], sum(peaks.histogram()[9:])))
    lowest = min((n, a, b, i) for (a, b), values in counts.items()
                 for i, (_, n) in enumerate(values))
    print("Checked", len(counts) * 8, "comparisons. Minimum changed pixels, roles, palette:", *lowest)
    print("Pairs with <= 1% of tile pixels differing by >8/255 in every faction")
    for (a, b), values in counts.items():
        pixels = [n for _, n in values]
        if max(pixels) <= 163:
            print(a, b, "pixels", min(pixels), max(pixels), "of 16384")
    print("Exact matches by faction (0-7)")
    for pair, values in counts.items():
        if (0, 0) in values:
            print(*pair, [i for i, v in enumerate(values) if v == (0, 0)])
    if args.require_distinct and lowest[0] <= 163:
        raise SystemExit("Near-duplicate catalog tiles")


if __name__ == "__main__":
    main()
