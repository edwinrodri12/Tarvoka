"""Export the desktop inspection pack from a committed revision and baked SFX."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from audit_sfx_pack import inventory, pck_resources, verify_pcm_reference

ROOT = Path(__file__).resolve().parents[1]
SCENE = "scenes/UnitArtStudioWeb.tscn"
BANK = "assets/generated/sfx_pcm_v32"
REFERENCE = re.compile(r"""["']res://([\w./-]+\.(?:gd|tscn))["']""")


def dependencies(project):
    # Godot 4.3's scenes-only export skips script inheritance and string loads.
    pending = [SCENE]
    resources = set()
    while pending:
        path = pending.pop()
        if path in resources:
            continue
        if ".." in Path(path).parts or not path.startswith(("scripts/", "scenes/")):
            raise ValueError(path)
        resources.add(path)
        pending.extend(REFERENCE.findall((project/path).read_text(encoding="utf-8")))
    if {p for p in resources if p.endswith(".tscn")} != {SCENE}:
        raise ValueError("Review added scene dependencies")
    return sorted(resources)


def stage(project, revision):
    paths = ["scripts", "scenes", "project.godot", "assets/branding", "assets/factions", "assets/buildings"]
    tree = subprocess.check_output(["git", "archive", revision, *paths], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-"], cwd=project, input=tree, check=True)
    bank = project/BANK
    bank.mkdir(parents=True, exist_ok=True)
    for effect in (ROOT/BANK).glob("*.res"):
        shutil.copyfile(effect, bank/effect.name)
    if len(list(bank.glob("*.res"))) != 67:
        raise ValueError("Bake the 67 SFX before exporting")
    cfg = project/"project.godot"
    body = cfg.read_text().replace("scenes/Main.tscn", SCENE)
    body = body.replace('config/name="TARVOKA"', 'config/name="TARVOKA Studio"')
    cfg.write_text(re.sub(r"^CampaignAudioRouter=.*$", "", body, flags=re.M))
    (project/"assets/art_studio_revision.txt").write_text(revision[:7]+"\n")
    resources = dependencies(project)
    paths = ", ".join(f'"res://{p}"' for p in resources)
    (project/"export_presets.cfg").write_text(f'''[preset.0]
name="TARVOKA Studio"
platform="Linux/X11"
runnable=true
export_filter="resources"
export_files=PackedStringArray({paths})
include_filter="assets/art_studio_revision.txt,assets/branding/*,assets/factions/*,assets/buildings/*,{BANK}/*.res"
exclude_filter="*.md,*.json"
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
''')
    return resources


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--godot", default="godot")
    cli.add_argument("--rev", default="HEAD")
    args = cli.parse_args()
    revision = subprocess.check_output(["git", "rev-parse", "--verify", "--end-of-options",
                                        args.rev+"^{commit}"], cwd=ROOT, text=True).strip()
    files, manifest = inventory(ROOT/BANK)
    verify_pcm_reference(manifest, json.loads((ROOT/"docs/sfx_pcm_v32_reference.json").read_text()))
    with tempfile.TemporaryDirectory() as folder:
        project = Path(folder)
        resources = stage(project, revision)
        pack = project.parent/(project.name+".pck")
        try:
            result = subprocess.run([args.godot, "--headless", "--export-pack", "TARVOKA Studio", str(pack)],
                                    cwd=project, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            logs = result.stdout
            scripts = {p+"c" for p in resources if p.endswith(".gd")}
            compiled = set(re.findall(r"Storing File: res://(scripts/\S+\.gdc)", logs))
            if result.returncode or "ERROR:" in logs or scripts != compiled or logs.count("Storing File: res://"+BANK+"/")!=67:
                raise RuntimeError("\n".join(line for line in logs.splitlines() if "ERROR:" in line)[:2000]
                                   or "Unexpected script or SFX inventory")
            pck_resources(pack, files)
            with pack.open("rb") as source, args.output.open("xb") as target:
                shutil.copyfileobj(source, target)
            print(revision, len(compiled), "scripts, 67 SFX", hashlib.sha256(pack.read_bytes()).hexdigest())
        finally:
            pack.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
