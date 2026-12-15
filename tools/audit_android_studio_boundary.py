"""Audit actual Godot Android data ZIPs and playable APK resource boundaries."""
import argparse
import re
import zipfile
from pathlib import Path, PurePosixPath

STUDIO_SOURCES = {
    "CombinedArtStudioWeb", "UnitArtStudioWeb", "BastionStudioAdapter",
    "M04StudioControlsV1", "M04StudioFrameV1",
    "Headquarters3D", "HeadquartersProductionV13", "HeadquartersSpriteStudioV16",
    "HeadquartersCityBatch3D", "HeadquartersEmblems3D", "HeadquartersFinish3D",
    "HeadquartersDetail3D", "HeadquartersHero4", "HeadquartersArchitectureV7",
    "HeadquartersFinishV8", "HeadquartersReadabilityV9", "HeadquartersSurfaceV10",
    "HeadquartersRefinementV11", "HeadquartersSilhouetteV12",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def resource_names(names, apk):
    """Godot's Android APK stores res:// project data under assets/."""
    result = []
    for name in names:
        if apk:
            if not name.startswith("assets/"):
                continue
            name = name[len("assets/"):]
        else:
            name = name.removeprefix("res://")
        name = name.removeprefix("res://")
        if not name or name.endswith("/"):
            continue
        require("\\" not in name and not name.startswith("/") and
                all(part not in ("", ".", "..") for part in name.split("/")),
                "Ambiguous project resource path: " + name)
        result.append(name)
    require(len(result) == len(set(result)), "Duplicate normalized project resource path")
    return result


def forbidden_resource(name):
    parts = PurePosixPath(name).parts
    leaf = parts[-1]
    if any(leaf == stem or leaf.startswith(stem + ".") for stem in STUDIO_SOURCES):
        return True
    # Accept both res://tests and an assets/tests project directory. The latter
    # is distinct from the Android assets/ container prefix.
    if parts[0] == "tests" or parts[:2] == ("assets", "tests"):
        return True
    # Disposable lifecycle reference/receipts are never game assets.
    if parts[0] in ("lifecycle-input", "artifacts") or leaf in ("battle-reference.json", "battle-reference.sha256", "pending-reference.json", "pending-reference.sha256"):
        return True
    if any(part.startswith(("qa_android_", "qa_sfx_")) for part in parts):
        return True
    # Excluded studio scenes must not be resurrected through .tscn.remap.
    if parts[0] == "scenes" and re.fullmatch(r".*Studio.*\.tscn(?:\.remap)?", leaf):
        return True
    return False


M04_COMPILED = (
    "M04FrigateV1", "M04BattleMotionV1", "M04BattleReceiptsV1",
    "BattleTerrain3D", "Battle3DMapView",
    "M08SurfaceDroneV1", "M08BattleMotionV1", "M08BattleReceiptsV1",
)


def require_m04_compiled(archive, names):
    for stem in M04_COMPILED:
        path = "scripts/ui/" + stem
        compiled = path + ".gdc"
        remap = path + ".gd.remap"
        require(compiled in names and remap in names,
                "Missing compiled naval module: " + stem)
        bytecode = archive.read("assets/" + compiled)
        require(len(bytecode) > 12 and bytecode[:4] == b"GDSC",
                "Invalid compiled naval module: " + stem)
        expected = ('[remap]\n\npath="res://' + compiled + '"\n').encode("utf-8")
        require(archive.read("assets/" + remap) == expected,
                "Invalid naval remap: " + stem)


def inspect(path, apk=False, require_m04_motion=False):
    require(not require_m04_motion or apk, "M04 compiled check requires APK")
    with zipfile.ZipFile(path) as archive:
        require(archive.testzip() is None, "Corrupted export")
        all_names = archive.namelist()
        require(len(all_names) == len(set(all_names)), "Duplicate archive entry")
        names = resource_names(all_names, apk)
        forbidden = [name for name in names if forbidden_resource(name)]
        require(not forbidden, "Authoring/QA sources leaked into playable export: " + repr(forbidden))
        for faction in [str(i) for i in range(8)] + ["neutral"]:
            expected = f"hq_{faction}.png"
            require(any(
                name.endswith("/" + expected) or name.endswith("/" + expected + ".import")
                or ("/.godot/imported/" in "/" + name and PurePosixPath(name).name.startswith(expected + "-"))
                for name in names
            ), "Missing baked HQ sprite: " + expected)
        require(any(re.fullmatch(r"scenes/Main\.tscn(?:\.remap)?", n) for n in names),
                "Missing playable scene")
        if apk:
            require("AndroidManifest.xml" in all_names, "Missing APK manifest")
            require("project.binary" in names, "Missing compiled Godot project configuration")
            if require_m04_motion:
                require_m04_compiled(archive, names)
                print("PASS Android M04/M08 compiled module boundary: 8 GDSC/remap pairs")
            print(f"PASS Android playable APK boundary: {len(names)} resources; Main scene; 9 baked HQ sprites; no studio/QA source")
        else:
            print(f"PASS Android studio boundary: {len(names)} entries; 9 baked HQ sprites; no studio/QA source")
        return names


def export_resource_zip(apk, destination, names):
    """Repack only already-audited APK project resources, with exact bytes.

    The output is for Linux Godot resource tests, never an Android installable.
    """
    destination = Path(destination)
    require(not destination.exists(), "Resource ZIP already exists")
    require("project.binary" in names, "Missing compiled project")
    created = False
    try:
        with zipfile.ZipFile(apk) as source, zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_STORED) as output:
            created = True
            for name in names:
                output.writestr(name, source.read("assets/" + name))
        with zipfile.ZipFile(apk) as source, zipfile.ZipFile(destination) as result:
            require(result.namelist() == names and result.testzip() is None, "Resource ZIP inventory/CRC mismatch")
            for name in names:
                require(source.read("assets/" + name) == result.read(name), "Resource bytes differ: " + name)
    except Exception:
        if created:
            destination.unlink(missing_ok=True)
        raise
    print(f"PASS APK resource ZIP: {len(names)} exact project resources; not Android execution")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("--apk", action="store_true", help="Audit actual APK assets/ rather than project-data ZIP")
    parser.add_argument("--require-m04-motion", action="store_true",
                        help="Require M04/M08 and map compiled modules in a playable APK")
    parser.add_argument("--resource-zip", help="Write a byte-exact project-resource ZIP for isolated Linux Godot QA (requires --apk)")
    args = parser.parse_args()
    try:
        require(not args.resource_zip or args.apk, "Resource ZIP requires APK")
        names = inspect(args.archive, args.apk, args.require_m04_motion)
        if args.resource_zip:
            export_resource_zip(args.archive, args.resource_zip, names)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android playable resource audit failed: " + str(error) + "\n")
