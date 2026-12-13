"""Audit actual Godot Android data ZIPs and playable APK resource boundaries."""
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
G11_LAB_SOURCES = {"G11AndroidStressLab", "G11AndroidPerfLab"}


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
    if any(leaf == stem or leaf.startswith(stem + ".") for stem in STUDIO_SOURCES | G11_LAB_SOURCES):
        return True
    # Accept both res://tests and an assets/tests project directory. The latter
    # is distinct from the Android assets/ container prefix.
    if parts[0] == "tests" or parts[:2] == ("assets", "tests"):
        return True
    # Disposable lifecycle reference/receipts are never game assets.
    if parts[0] in ("lifecycle-input", "artifacts") or leaf in ("battle-reference.json", "battle-reference.sha256", "pending-reference.json", "pending-reference.sha256"):
        return True
    if any(part.startswith("qa_android_") for part in parts):
        return True
    # Excluded studio scenes must not be resurrected through .tscn.remap.
    if parts[0] == "scenes" and re.fullmatch(r".*Studio.*\.tscn(?:\.remap)?", leaf):
        return True
    # Godot 4.3 exports scenes as compiled .scn files under .godot/exported.
    # Reject the compiled payload too, even if its source remap is absent.
    if parts[:2] == (".godot", "exported"):
        compiled = re.fullmatch(r"export-[0-9a-f]{32}-(.*)\.scn", leaf)
        if compiled and ("Studio" in compiled[1] or compiled[1] in G11_LAB_SOURCES):
            return True
    return False


REMAP_PATH = re.compile(r'^path(?:\.[A-Za-z0-9_.-]+)?\s*=\s*"res://([^"\r\n]+)"\s*$')
REMAP_KEY = re.compile(r'^path(?:\.[^\s=]*)?\s*=')
MAX_REMAP_BYTES = 65536


def remap_targets(raw, name):
    """Read the exported Godot 4.3 remap format, not the editor import cache."""
    require(len(raw) <= MAX_REMAP_BYTES, "Oversized remap: " + name)
    try:
        text = raw.removesuffix(b"\0").decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ValueError("Invalid remap encoding: " + name) from exc
    require("\0" not in text, "Unexpected NUL in remap: " + name)
    section = None
    seen_section = False
    targets = {}
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            if section == "remap":
                require(not seen_section, "Duplicate remap section: " + name)
                seen_section = True
            continue
        if section != "remap" or not REMAP_KEY.match(line):
            continue
        match = REMAP_PATH.fullmatch(line)
        require(match is not None, "Invalid remap path: " + name)
        target = match[1]
        key = line.split("=", 1)[0].strip()
        require(key not in targets, "Duplicate remap path: " + name)
        require("\\" not in target and all(part not in ("", ".", "..") for part in target.split("/"))
                and not target.endswith((".remap", ".import")) and not forbidden_resource(target),
                "Unsafe remap target: " + name)
        targets[key] = target
    require(bool(targets), "Missing remap path: " + name)
    return tuple(targets.values())


def verify_apk_remaps(archive):
    """Check every exported remap/import target exists as nonempty APK data."""
    entries = {}
    for item in archive.infolist():
        for name in resource_names([item.filename], True):
            require(name not in entries, "Duplicate normalized project resource path")
            entries[name] = item
    checked = 0
    for name, item in entries.items():
        if not name.endswith((".remap", ".import")):
            continue
        require(item.file_size <= MAX_REMAP_BYTES, "Oversized remap: " + name)
        for target in remap_targets(archive.read(item), name):
            require(target in entries and entries[target].file_size > 0,
                    "Missing or empty remap target: " + name + " -> " + target)
        checked += 1
    return checked


def inspect(path, apk=False):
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
            remaps = verify_apk_remaps(archive)
            print(f"PASS Android playable APK boundary: {len(names)} resources; Main scene; 9 baked HQ sprites; {remaps} remaps/imports resolved; no studio/QA source")
        else:
            print(f"PASS Android studio boundary: {len(names)} entries; 9 baked HQ sprites; no studio/QA source")
        return names


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("--apk", action="store_true", help="Audit actual APK assets/ rather than project-data ZIP")
    args = parser.parse_args()
    try:
        inspect(args.archive, args.apk)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android playable resource audit failed: " + str(error) + "\n")
