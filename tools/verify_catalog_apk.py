"""Check the exported Godot resources, including imported texture targets."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
from zipfile import ZipFile

SCRIPTS = (
    "ArsenalHomeScreen", "ArsenalPreview3D", "ModelCatalog3D", "UnitArtIcon",
    "UnitDossierView", "CommandMenu", "Battle3DMapView", "BattlePublicMotion3D",
    "BattleRouteMotion", "BattleTerrain3D", "TankTrackAlignmentV31", "SkirmishMapCatalog",
)


def verify(apk):
    with ZipFile(apk) as z:
        members = set(z.namelist())
        if len(members) != len(z.infolist()):
            raise ValueError("Duplicate archive paths")
        for script in SCRIPTS:
            base = f"assets/scripts/ui/{script}.gd"
            if z.read(base+"c")[:4] != b"GDSC" or f"res://scripts/ui/{script}.gdc".encode() not in z.read(base+".remap"):
                raise ValueError(f"Invalid script or remap for {script}")
        hashes = {}
        for index in range(-1, 8):
            name = f"faction_{index}.png"
            remap = z.read(f"assets/assets/catalog/{name}.import").decode()
            paths = re.findall(r'^path="res://(\.godot/imported/[^/"]+\.ctex)"$', remap, re.M)
            if len(paths) != 1 or not paths[0].startswith(".godot/imported/"+name+"-"):
                raise ValueError(f"Unexpected texture mapping for {name}")
            texture = z.read("assets/"+paths[0])
            expected = (b"GST2", 1, 896, 128 if index == -1 else 768)
            if struct.unpack_from("<4sIII", texture) != expected:
                raise ValueError(f"Unexpected compressed texture header for {name}")
            hashes[name] = hashlib.sha256(texture).hexdigest()
        if len(set(hashes.values())) != 9:
            raise ValueError("Repeated faction texture")
        return {"scripts": list(SCRIPTS), "texture_sha256": hashes}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    print(json.dumps(verify(parser.parse_args().apk), indent=2))
