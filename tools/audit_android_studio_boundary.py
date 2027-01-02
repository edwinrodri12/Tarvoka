"""Audit actual Godot Android data ZIPs and playable APK resource boundaries."""
import argparse
import re
import zipfile
from pathlib import Path, PurePosixPath

STUDIO_SOURCES = {
    "CombinedArtStudioWeb", "UnitArtStudioWeb", "BastionStudioAdapter",
    "M04StudioControlsV1", "M04StudioFrameV1",
    "M03StudioControlsV1", "M03StudioFrameV1",
    "M07StudioControlsV1", "M07StudioFrameV16",
    "M08StudioControlsV1", "M08StudioFrameV1",
    "AttackHelicopterNightStudioV144", "G13InspectionStudio", "LogisticStudioCanteenReview",
    "Headquarters3D", "HeadquartersProductionV13", "HeadquartersSpriteStudioV16",
    "HeadquartersCityBatch3D", "HeadquartersEmblems3D", "HeadquartersFinish3D",
    "HeadquartersDetail3D", "HeadquartersHero4", "HeadquartersArchitectureV7",
    "HeadquartersFinishV8", "HeadquartersReadabilityV9", "HeadquartersSurfaceV10",
    "HeadquartersRefinementV11", "HeadquartersSilhouetteV12",
    # Sources of the finished base models: the game ships their baked meshes.
    "Airbase3DV1", "AirbaseDetailV9", "AirbaseDoorRigV2",
    "AirbaseExteriorV6", "AirbaseFinishV8", "AirbaseFractureV12",
    "AirbaseHangarV2", "AirbaseMaterialsV7", "AirbaseStructureV10",
    "AirbaseTrussesV11", "NavalBase3DV1", "NavalBaseBerthsV3",
    "NavalBaseDetailV2", "NavalBoardingDetailV7", "NavalContactFinishV11",
    "NavalFendersV8", "NavalFinalContactV12", "NavalInspectionV13",
    "NavalMarineFinishV4", "NavalMooringAlignmentV10", "NavalNightReadabilityV6",
    "NavalSculptedFendersV9", "NavalYardSignalsV5",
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
    # Network pilots are for isolated desktop QA until the service is deployed.
    if parts[0] == "backend" or parts[:2] == ("scripts", "online"):
        return True
    if re.fullmatch(r"(?:export-[a-f0-9]+-)?(?:Online\w*|Workshop\w*|CommunityMapEditorPrototype)\.(?:tscn(?:\.remap)?|scn)", leaf):
        return True
    if leaf.startswith(("G11AndroidPerfLab.", "G11PerfSamples.")) or re.fullmatch(r"(?:export-[a-f0-9]+-)?G11AndroidStressLab\.(?:tscn(?:\.remap)?|scn)", leaf):
        return True
    if name in ("docs/sfx_pcm_v32_reference.json", "assets/generated/sfx_pcm_v32/bake-timing.json"):
        return True
    if any(leaf == stem or leaf.startswith(stem + ".") for stem in STUDIO_SOURCES):
        return True
    # Accept both res://tests and an assets/tests project directory. The latter
    # is distinct from the Android assets/ container prefix.
    if parts[0] in ("tests", "tools") or parts[0].startswith("qa_sfx_") or parts[:2] == ("assets", "tests"):
        return True
    # Disposable lifecycle reference/receipts are never game assets.
    if parts[0] in ("lifecycle-input", "artifacts") or leaf in ("battle-reference.json", "battle-reference.sha256", "pending-reference.json", "pending-reference.sha256"):
        return True
    if any(part.startswith("qa_android_") for part in parts):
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


def verify_playable_routes(archive, names, project):
    """Cross-check the source checkout against the compiled Android package.

    Verify literal load/preload targets. Computed paths need runtime tests.
    """
    scenes = ["Main"] + [f"CampaignChapter{i:02d}" for i in range(1, 51)]
    required = {"scripts/audio/CampaignAudioRouter.gd", "scripts/ui/OrderPractice.gd"}
    binaries = set()

    def check_pair(path, expected, magic):
        sidecar = path + ".remap"
        require(sidecar in names, "Missing Android remap: " + path)
        metadata = archive.read("assets/" + sidecar).decode("utf-8")
        mappings = re.findall(r'^path="res://([^"]+)"$', metadata, re.M)
        require(len(mappings) == 1 and re.fullmatch(expected, mappings[0]) and mappings[0] in names,
                "Invalid Android remap: " + path)
        member = "assets/" + mappings[0]
        require(member not in binaries, "Duplicate Android target: " + member)
        binaries.add(member)
        with archive.open(member) as stream:
            require(stream.read(4) == magic and archive.getinfo(member).file_size > 12,
                    "Invalid Android binary: " + member)

    for scene in scenes:
        path = "scenes/" + scene + ".tscn"
        check_pair(path, r"\.godot/exported/\d+/export-[0-9a-f]{32}-" + scene + r"\.scn", b"RSRC")
        source = (project / path).read_text(encoding="utf-8")
        scripts = re.findall(r'path="res://(scripts/[^"]+\.gd)"', source)
        require(scripts, "Missing scene script in source: " + path)
        required.update(scripts)

    scripts = {n.removesuffix(".remap") for n in names
               if n.startswith("scripts/") and n.endswith(".gd.remap")}
    for path in sorted(scripts):
        check_pair(path, re.escape(path + "c"), b"GDSC")
        source = (project / path).read_text(encoding="utf-8")
        required.update(re.findall(r"""\b(?:preload|load)\(\s*["']res://(scripts/[\w./-]+\.gd)["']""", source))
    require(required <= scripts, "Missing packaged dependencies: " + repr(sorted(required - scripts)))
    print(f"PASS Android routes: Main + 50 chapters, {len(scripts)} compiled script pairs, literal script dependencies")


def inspect(path, apk=False, require_m04_motion=False, project=None):
    require(project is None or apk, "Project route check requires APK")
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
            if project is not None:
                verify_playable_routes(archive, set(names), project)
            if require_m04_motion:
                require_m04_compiled(archive, names)
                print("PASS Android M04/M08 compiled module boundary: 8 GDSC/remap pairs")
            print(f"PASS Android playable APK boundary: {len(names)} resources; Main scene; 9 baked HQ sprites; no studio/QA source")
        else:
            print(f"PASS Android studio boundary: {len(names)} entries; 9 baked HQ sprites; no studio/QA source")
        return names


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("--apk", action="store_true", help="Audit actual APK assets/ rather than project-data ZIP")
    parser.add_argument("--require-m04-motion", action="store_true",
                        help="Require M04/M08 and map compiled modules in a playable APK")
    parser.add_argument("--project", type=Path, help="Check compiled routes against this source checkout")
    args = parser.parse_args()
    try:
        inspect(args.archive, args.apk, args.require_m04_motion, args.project)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android playable resource audit failed: " + str(error) + "\n")
