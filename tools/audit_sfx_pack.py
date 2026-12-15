#!/usr/bin/env python3
"""Verify every native baked SFX resource in an actual Android APK or Godot 4.3 Web PCK."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import zipfile

PREFIX = "assets/generated/sfx_pcm_v32/"
MAX_RESOURCE = 2 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def reject_private_audio(names):
    """The V32 delivery must not include experimental PCM or QA helper resources."""
    for name in names:
        path = '/' + name.replace('res://', '', 1).lower().lstrip('/')
        private = (
            '/tools/audio_candidates/' in path
            or '/assets/generated/sfx_pcm_v33/' in path
            or '/assets/generated/sfx_pcm_v34/' in path
            or bool(re.search(r'/sfxloopcentercandidatev33\.(?:gd|gdc)(?:\.remap)?$', path))
            # Unique private WAV names in this tree; native import loses parent.
            or bool(re.search(r'/\.godot/imported/(?:construction|production)\.wav-[0-9a-f]{32}\.[a-z0-9]+$', path))
        )
        need(not private, 'Private audio candidate packaged: ' + name)


def inventory(folder):
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    cues = manifest["cues"]
    need(manifest["schema"] == 1 and manifest["count"] == len(cues) and 0 < len(cues) <= 256, "invalid manifest")
    need(all(re.fullmatch("[a-z0-9_]+", name) for name in cues), "invalid cue names")
    expected = {name + ".res" for name in cues}
    need({p.name for p in folder.glob("*.res")} == expected, "generated resource inventory differs")
    files = {}
    for name in sorted(expected):
        path = folder / name
        need(0 < path.stat().st_size <= MAX_RESOURCE, "invalid resource size: " + name)
        data = path.read_bytes()
        need(data[:4] == b"RSRC", "not a native uncompressed binary resource: " + name)
        files[PREFIX + name] = data
    return files, manifest


def verify_pcm_reference(manifest, reference):
    """Pin manifest PCM to certified native WAVs, not merely the current bake."""
    def require(ok, message):
        if not ok:
            raise ValueError(message)
    require(type(reference) is dict and reference.get("schema") == 1 and reference.get("sample_rate") == 22050, "invalid PCM reference")
    cues = manifest["cues"]
    rows = {}
    loops = 0
    for name, row in cues.items():
        require(type(row) is dict and type(row.get("bytes")) is int and row["bytes"] > 0 and row["bytes"] % 2 == 0, "invalid PCM byte count: " + name)
        require(type(row.get("pcm_sha256")) is str and re.fullmatch(r"[0-9a-f]{64}", row["pcm_sha256"]) is not None, "invalid PCM digest: " + name)
        require(type(row.get("loop")) is bool, "invalid loop metadata: " + name)
        rows[name] = {"bytes": row["bytes"], "pcm_sha256": row["pcm_sha256"]}
        loops += row["loop"]
    total = sum(row["bytes"] for row in rows.values())
    require(manifest.get("count") == reference.get("count") == len(rows) and manifest.get("pcm_bytes") == reference.get("pcm_bytes") == total, "PCM reference totals differ")
    require(manifest.get("loops") == loops, "PCM loop total differs")
    if "loop_cues" in reference:
        expected = reference["loop_cues"]
        require(type(expected) is list and all(type(name) is str for name in expected), "invalid reference loop inventory")
        require(expected == sorted(set(expected)) and set(expected).issubset(rows), "invalid reference loop inventory")
        actual = sorted(name for name, row in cues.items() if row["loop"])
        require(actual == expected, "PCM loop identities differ from certified reference")
    digest = hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()
    require(digest == reference.get("identity_sha256"), "packaged PCM differs from certified reference")
    return digest


def apk_resources(path, files):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        need(len(names) == len(set(names)), "duplicate APK entries")
        reject_private_audio(names)
        expected = {"assets/" + name for name in files}
        actual = {n for n in names if n.startswith("assets/" + PREFIX) and n.endswith(".res")}
        need(actual == expected, "APK SFX resource inventory differs")
        for name, data in files.items():
            member = "assets/" + name
            need(archive.getinfo(member).file_size == len(data), "APK resource size differs: " + name)
            need(archive.read(member) == data, "APK resource bytes differ: " + name)


def pck_resources(path, files):
    size = path.stat().st_size
    with path.open("rb") as pack:
        header = pack.read(100)
        need(len(header) == 100, "truncated PCK header")
        magic, version, major, minor, patch, flags, base = struct.unpack_from("<4sIIIIIQ", header)
        count, = struct.unpack_from("<I", header, 96)
        need((magic,version,major,minor,patch,flags) == (b"GDPC",2,4,3,0,0), "unsupported PCK format")
        need(100 <= base <= size and 0 < count <= 100000, "invalid PCK index")
        seen = set()
        audio = {}
        for _ in range(count):
            raw = pack.read(4)
            need(len(raw) == 4, "truncated path length")
            length, = struct.unpack("<I", raw)
            need(0 < length <= 4096 and length % 4 == 0 and pack.tell() + length + 36 <= base, "invalid PCK entry")
            name = pack.read(length).rstrip(b"\0").decode("utf-8")
            offset, length_bytes, checksum, entry_flags = struct.unpack("<QQ16sI", pack.read(36))
            need(name.startswith("res://") and "\0" not in name and name not in seen, "invalid or duplicate PCK path")
            seen.add(name)
            need(base + offset <= size and length_bytes <= size-base-offset, "PCK entry out of bounds")
            relative = name[6:]
            if relative.startswith(PREFIX) and relative.endswith(".res"):
                audio[relative] = (base+offset,length_bytes,checksum,entry_flags)
        reject_private_audio(seen)
        need(set(audio) == set(files), "PCK SFX resource inventory differs")
        for name, data in files.items():
            offset, length_bytes, checksum, entry_flags = audio[name]
            need(entry_flags == 0 and length_bytes == len(data), "PCK resource size/flags differ: " + name)
            pack.seek(offset)
            actual = pack.read(length_bytes)
            need(hashlib.md5(actual).digest() == checksum, "PCK internal checksum differs: " + name)
            need(actual == data, "PCK resource bytes differ: " + name)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--generated", type=Path, required=True)
    kind = p.add_mutually_exclusive_group(required=True)
    kind.add_argument("--apk", type=Path)
    kind.add_argument("--pck", type=Path)
    p.add_argument("--reference", type=Path, help="pinned certified native PCM identity")
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    files, manifest = inventory(args.generated)
    pcm_identity = verify_pcm_reference(manifest, json.loads(args.reference.read_text(encoding="utf-8"))) if args.reference else None
    if args.apk:
        apk_resources(args.apk, files)
    else:
        pck_resources(args.pck, files)
    receipt = {"schema": 1, "package": (args.apk or args.pck).name,
               "count": len(files), "pcm_bytes": manifest["pcm_bytes"], "loops": manifest["loops"],
               "resources": {name: {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()} for name,data in files.items()}}
    receipt["reference_comparison"] = pcm_identity is not None
    if pcm_identity is not None:
        receipt["pcm_identity_sha256"] = pcm_identity
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(receipt,indent=2)+"\n",encoding="utf-8")
    print(f"PASS packaged SFX: {len(files)} exact native binary resources, {manifest['pcm_bytes']} PCM bytes")


if __name__ == "__main__":
    main()
