#!/usr/bin/env python3
"""Reuse production ZIP resource auditors on the exact game asset APK of an audited split set.
Size accounting is ZIP storage, not Play download or installed disk usage.
"""
import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import zipfile

from verify_android_installed_splits import expected_hashes
from verify_android_native_elf import require
from verify_android_release_bundle import sha256

# Godot's Gradle template can place the whole game in an install-time
# asset pack. The signed split receipt, never a filename, selects the owner.
INSTALL_PACK = "assetPackInstallTime"


def asset_split(receipt):
    return INSTALL_PACK if any(e["split"] == INSTALL_PACK for e in receipt["apks"]) else ""


def category(name):
    if name.startswith("lib/"):
        return "native"
    if name.startswith("assets/"):
        rel = name.removeprefix("assets/")
        if rel.startswith("assets/audio/music/") or rel.endswith(".oggvorbisstr"):
            return "music"
        if rel.startswith("assets/generated/sfx_pcm_v32/") or rel.startswith("assets/audio/v1/"):
            return "sound_effects"
        if rel.endswith((".ctex", ".stex", ".png", ".webp", ".jpg")):
            return "textures_images"
        if rel.endswith((".gdc", ".gd", ".gd.remap")):
            return "scripts"
        return "game_assets_other"
    if name.startswith("classes") and name.endswith(".dex"):
        return "dex"
    if name.startswith("res/") or name == "resources.arsc":
        return "android_resources"
    if name.startswith("META-INF/") or name == "AndroidManifest.xml":
        return "android_metadata"
    return "other"


def inventory(path, owns_assets):
    totals = defaultdict(lambda: {"entries": 0, "compressed_bytes": 0, "raw_bytes": 0})
    largest = []
    with zipfile.ZipFile(path) as z:
        entries = z.infolist()
        require(len(entries) == len({i.filename for i in entries}), "Duplicate ZIP entries")
        require(z.testzip() is None, "Invalid APK ZIP CRC")
        has_assets = False
        for i in entries:
            if i.is_dir():
                require(i.file_size == i.compress_size == 0, "Unexpected directory ZIP payload")
                continue
            if i.filename.startswith("assets/"):
                has_assets = True
            row = totals[category(i.filename)]
            row["entries"] += 1
            row["compressed_bytes"] += i.compress_size
            row["raw_bytes"] += i.file_size
            largest.append({"path": i.filename, "compressed_bytes": i.compress_size,
                            "raw_bytes": i.file_size})
        require(owns_assets == has_assets, "Unexpected asset distribution: require one exclusive game asset split")
        compressed = sum(r["compressed_bytes"] for r in totals.values())
        overhead = path.stat().st_size - compressed
        require(overhead >= 0, "ZIP accounting mismatch")
        return {"bytes": path.stat().st_size, "categories": dict(sorted(totals.items())),
                "zip_overhead_bytes": overhead,
                "largest_entries": sorted(largest, key=lambda x: (-x["compressed_bytes"], x["path"]))[:20]}


def identify(receipt, apks):
    expected, _, _ = expected_hashes(receipt)
    by_hash = {e["sha256"]: e["split"] for e in receipt["apks"]}
    owner = asset_split(receipt)
    seen, reports, asset_path = set(), [], None
    for path in apks:
        h = sha256(path)
        require(h in by_hash and h not in seen, "APK is missing from receipt or duplicated")
        seen.add(h)
        split = by_hash[h]
        row = inventory(path, split == owner)
        require(sha256(path) == h, "APK changed during inventory")
        reports.append({"sha256": h, "split": split, **row})
        if split == owner:
            asset_path = path
    require(seen == set(expected) and asset_path is not None, "Incomplete audited split set")
    return asset_path, sorted(reports, key=lambda r: r["split"])


def asset_hashes(path, bundle=False, module="base"):
    result = {}
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        require(len(entries) == len({i.filename for i in entries}), "Duplicate ZIP entries")
        for item in entries:
            name = item.filename
            if bundle:
                parts = name.split("/", 2)
                if len(parts) < 3 or parts[1] != "assets":
                    continue
                require(parts[0] == module, f"Asset module outside {module}: " + parts[0])
                name = name.removeprefix(module + "/")
            if not name.startswith("assets/") or item.is_dir():
                continue
            require("\\" not in name and all(p not in ("", ".", "..") for p in name.split("/")),
                    "Ambiguous asset path: " + name)
            digest = hashlib.sha256()
            with archive.open(item) as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(chunk)
            result[name] = {"sha256": digest.hexdigest(), "bytes": item.file_size}
    require(bool(result), "No game assets to compare")
    return result


def verify_bundle_assets(bundle, asset_apk, expected_digest, module="base"):
    require(module in ("base", INSTALL_PACK), "Unknown asset module")
    require(sha256(bundle) == expected_digest, "AAB differs from split receipt")
    expected = asset_hashes(bundle, bundle=True, module=module)
    actual = asset_hashes(asset_apk)
    require(expected.keys() == actual.keys(), "AAB and game APK asset inventory differs")
    for name in expected:
        require(actual[name] == expected[name], "AAB and game APK asset bytes differ: " + name)
    require(sha256(bundle) == expected_digest, "AAB changed during asset comparison")
    canonical = json.dumps(expected, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return {"count": len(expected), "raw_bytes": sum(r["bytes"] for r in expected.values()),
            "inventory_sha256": hashlib.sha256(canonical).hexdigest()}


def run_auditor(project, out, name, args):
    with (out / (name + ".log")).open("x", encoding="utf-8") as log:
        subprocess.run([sys.executable, *map(str, args)], cwd=project, stdout=log,
                       stderr=subprocess.STDOUT, check=True, timeout=300)


def audit(project, receipt, apks, out, bundle):
    asset_apk, reports = identify(receipt, apks)
    module = asset_split(receipt) or "base"
    assets = verify_bundle_assets(bundle, asset_apk, receipt["aab_sha256"], module)
    out.mkdir(parents=False, exist_ok=False)
    run_auditor(project, out, "boundary", ["tools/audit_android_studio_boundary.py", asset_apk,
                "--apk", "--project", ".", "--require-m04-motion"])
    run_auditor(project, out, "a03", ["tools/a03_distribution_contract.py", "--apk", asset_apk,
                "--output", out / "a03.json"])
    run_auditor(project, out, "music", ["tools/music/verify_ost43.py", "--apk", asset_apk,
                "--receipt", out / "music.json"])
    run_auditor(project, out, "sfx", ["tools/audit_sfx_pack.py", "--generated",
                "assets/generated/sfx_pcm_v32", "--apk", asset_apk, "--reference",
                "docs/sfx_pcm_v32_reference.json", "--output", out / "sfx.json"])
    a03 = json.loads((out / "a03.json").read_text())
    music = json.loads((out / "music.json").read_text())
    sfx = json.loads((out / "sfx.json").read_text())
    require(a03.get("status") == "a03_package_pass", "A03 audit did not certify package")
    require(music.get("count") == 43 and len(music.get("apk_resources", {})) == 43,
            "Expected 43 packaged OST tracks")
    require(sfx.get("count") == 67 and len(sfx.get("resources", {})) == 67 and
            sfx.get("loops") == 18 and sfx.get("reference_comparison") is True,
            "Expected 67 pinned SFX resources and 18 loops")
    require({sha256(p) for p in apks} == {r["sha256"] for r in reports},
            "APK set changed during resource audit")
    require(sha256(bundle) == receipt["aab_sha256"], "AAB changed during resource audit")
    categories = defaultdict(lambda: {"entries": 0, "compressed_bytes": 0, "raw_bytes": 0})
    for row in reports:
        for label, values in row["categories"].items():
            for k, v in values.items():
                categories[label][k] += v
    return {"scope": "audited_split_payload", "aab_sha256": receipt["aab_sha256"],
            "source_audit_scripts": ["boundary", "a03", "music", "sfx"],
            "asset_module": module, "asset_bytes_match_aab": True,
            "base_asset_bytes_match_aab": True if module == "base" else None,
            "asset_inventory": assets,
            "ost_tracks": 43, "sfx_resources": 67, "sfx_loops": 18,
            "apk_total_bytes": sum(r["bytes"] for r in reports),
            "zip_overhead_bytes": sum(r["zip_overhead_bytes"] for r in reports),
            "categories": dict(sorted(categories.items())), "apks": reports,
            "play_download_size_measured": False, "installed_size_measured": False,
            "runtime_validation": False, "play_approval": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project", type=Path, required=True)
    p.add_argument("--bundle", type=Path, required=True)
    p.add_argument("--split-receipt", type=Path, required=True)
    p.add_argument("--out-dir", type=Path, required=True)
    p.add_argument("apk", nargs="+", type=Path)
    a = p.parse_args()
    try:
        raw = a.split_receipt.read_bytes()
        report = audit(a.project.resolve(), json.loads(raw), [x.resolve() for x in a.apk], a.out_dir.resolve(), a.bundle.resolve())
        report["split_receipt_sha256"] = hashlib.sha256(raw).hexdigest()
        require(sha256(a.split_receipt) == report["split_receipt_sha256"], "Split receipt changed")
        with (a.out_dir / "payload.json").open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2, sort_keys=True)
            f.write("\n")
    except (OSError, ValueError, TypeError, AttributeError, EOFError, RuntimeError,
            subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        print("Payload audit FAILED: " + str(exc), file=sys.stderr)
        return 1
    print("PASS static split resources and ZIP size accounting; runtime remains unverified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
