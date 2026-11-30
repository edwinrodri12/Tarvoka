"""Audit the actual Godot Android project-data ZIP, not repository existence."""
import argparse
import re
import zipfile
from pathlib import PurePosixPath

STUDIO_SOURCES = {
    "CombinedArtStudioWeb", "UnitArtStudioWeb", "BastionStudioAdapter",
    "Headquarters3D", "HeadquartersProductionV13", "HeadquartersSpriteStudioV16",
    "HeadquartersCityBatch3D", "HeadquartersEmblems3D", "HeadquartersFinish3D",
    "HeadquartersDetail3D", "HeadquartersHero4", "HeadquartersArchitectureV7",
    "HeadquartersFinishV8", "HeadquartersReadabilityV9", "HeadquartersSurfaceV10",
    "HeadquartersRefinementV11", "HeadquartersSilhouetteV12",
}

def inspect(path):
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None, "Corrupted export"
        names = [name.removeprefix("res://").removeprefix("assets/") if name.startswith("assets/scripts/") else name.removeprefix("res://") for name in archive.namelist()]
        forbidden = []
        for name in names:
            leaf = PurePosixPath(name).name
            if any(leaf == stem or leaf.startswith(stem + ".") for stem in STUDIO_SOURCES):
                forbidden.append(name)
            if name.startswith("tests/") or name.startswith("assets/tests/"):
                forbidden.append(name)
        assert not forbidden, "Authoring/QA sources leaked into playable export: " + repr(forbidden)
        for faction in [str(i) for i in range(8)] + ["neutral"]:
            expected = f"hq_{faction}.png"
            assert any(
                name.endswith("/" + expected) or name.endswith("/" + expected + ".import")
                or ("/.godot/imported/" in "/" + name and PurePosixPath(name).name.startswith(expected + "-"))
                for name in names
            ), "Missing baked HQ sprite: " + expected
        assert any(re.search(r"(?:^|/)scenes/Main\.tscn(?:\.remap)?$", n) for n in names), "Missing playable scene"
        print(f"PASS Android studio boundary: {len(names)} entries; 9 baked HQ sprites; no studio/QA source")
if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("archive")
    inspect(parser.parse_args().archive)
