#!/usr/bin/env python3
"""Isolated A06 WebGL evidence, never a publication. Run in disposable checkout.

Set GITHUB_SHA to exact HEAD. Prepare, import/export Godot 4.3 Web Studio,
finalize, then serve build/web and run check_a06_shared_webgl.cjs with the
independent expected hashes emitted by finalize. Reuse the existing
focal exporter, not an alternative scene or set of game resources.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path

from prepare_a08_production_focal_export import prepare as prepare_shared, source
from review_a08_pck import inspect_pack

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/web"
EVIDENCE = ROOT / "build/qa/a06-focal-export"
PATHS = (
    "scripts/ui/A06TransportHelicopterV1.gd",
    "scripts/ui/BastionStudioAdapter.gd",
    "scripts/ui/UnitModels3D.gd",
    "scenes/UnitArtStudioWeb.tscn",
    "tools/check_a06_shared_webgl.cjs",
    "tools/a06_webgl_contract.cjs",
    "tools/test_a06_webgl_contract.cjs",
    "tools/check_a08_shared_webgl.cjs",
    "tools/review_a08_pck.py",
    "tools/prepare_a06_webgl_export.py",
    "tools/prepare_a08_production_focal_export.py",
)
STEMS = ("A06TransportHelicopterV1", "UnitModels3D", "BastionStudioAdapter")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def hashes():
    return {p: digest((ROOT / p).read_bytes()) for p in PATHS}


def prepare():
    commit = source()
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    (EVIDENCE / "identity.json").write_text(json.dumps({
        "source_commit": commit, "sources": hashes()
    }, indent=2) + "\n")
    prepare_shared()


def finalize():
    commit = source()
    record = json.loads((EVIDENCE / "identity.json").read_text())
    if record != {"source_commit": commit, "sources": hashes()}:
        raise ValueError("A06 source changed between preparation and export")
    for name in ("index.html", "index.js", "index.wasm", "index.pck"):
        if not (OUT / name).is_file() or (OUT / name).stat().st_size <= 0:
            raise ValueError("Missing actual Web Studio file: " + name)
    packed = (OUT / "index.pck").read_bytes()
    proof = inspect_pack(packed, False, STEMS)
    if len(proof["resources"]) != 8:
        raise ValueError("Incomplete actual compiled A06/shared source inventory")
    manifest = {
        "source_commit": commit,
        "bundle_sha256": digest(packed),
        "a06": "V1.2 EN REVISION",
        "a06_source_sha256": record["sources"][PATHS[0]],
        "a06_adapter_sha256": record["sources"][PATHS[1]],
        "a06_factory_sha256": record["sources"][PATHS[2]],
    }
    (EVIDENCE / "pck.json").write_text(json.dumps({
        **manifest, **proof
    }, indent=2) + "\n")
    (OUT / "studio-version.json").write_text(json.dumps(manifest, indent=2) + "\n")
    env = {
        "EXPECTED_SOURCE": commit, "EXPECTED_BUNDLE": manifest["bundle_sha256"],
        "EXPECTED_A06_MODEL": manifest["a06_source_sha256"],
        "EXPECTED_A06_ADAPTER": manifest["a06_adapter_sha256"],
        "EXPECTED_A06_FACTORY": manifest["a06_factory_sha256"],
    }
    (EVIDENCE / "expected.json").write_text(json.dumps(env, indent=2) + "\n")
    if os.environ.get("GITHUB_ENV"):
        with open(os.environ["GITHUB_ENV"], "a") as stream:
            for k, v in env.items():
                stream.write(k + "=" + v + "\n")
    print("PASS A06 FOCAL PACKAGE IDENTITY", json.dumps(manifest))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase", choices=("prepare", "finalize"))
    args = parser.parse_args()
    (prepare if args.phase == "prepare" else finalize)()
