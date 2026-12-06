"""Independent replay of exact actual tactical viewport raster pairs."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image

MODES = ("map", "close")
KINDS = ("baseline", "repeat", "indexed", "indexed_repeat")


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def audit(folder, expected_commit):
    receipt = json.loads((folder / "receipt.json").read_text())
    need(receipt["schema"] == 1 and receipt["source_commit"] == expected_commit and
         receipt["rendering_active"] is True, "wrong provenance or rendering mode")
    controller = receipt["controller"]
    need(controller["eligible"] == controller["installed"] == 4 and
         controller["rejected"] == 0 and controller["pending"] is False and
         type(receipt["frames"]) is int and 0 < receipt["frames"] <= 600,
         "incomplete real controller")
    expected = {f"{mode}_{kind}.png" for mode in MODES for kind in KINDS}
    need({p.name for p in folder.glob("*.png")} == expected, "wrong image coverage")
    rows = []
    for mode in MODES:
        images, hashes = [], {}
        for kind in KINDS:
            path = folder / f"{mode}_{kind}.png"
            with Image.open(path) as raw:
                need(raw.format == "PNG" and raw.size == (640, 400), "invalid PNG")
                img = raw.convert("RGBA")
            need(img.getchannel("A").getextrema() == (255, 255) and
                 any(a != b for a, b in img.convert("RGB").getextrema()), "transparent or blank image")
            images.append(img.tobytes())
            hashes[kind] = hashlib.sha256(path.read_bytes()).hexdigest()
        need(all(a == images[0] for a in images), "actual tactical raster drift: " + mode)
        rows.append({"mode": mode, "rgba_sha256": hashlib.sha256(images[0]).hexdigest(),
                     "png_sha256": hashes, "exact_comparisons": 3})
    need(rows[0]["rgba_sha256"] != rows[1]["rgba_sha256"], "camera views are identical")
    return {"source_commit": expected_commit, "png_count": 8, "exact_comparisons": 6,
            "views": rows, "scope": "actual native battle viewport, not Android device FPS"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=Path)
    parser.add_argument("--expected-commit", required=True)
    args = parser.parse_args()
    print(json.dumps(audit(args.folder, args.expected_commit), indent=2, sort_keys=True))
