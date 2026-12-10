#!/usr/bin/env python3
"""Offline metadata preflight for two CI-certified TARVOKA debug APKs.

Receipts must originate from trusted CI: matching bytes do not authenticate a
receipt or replace apksigner, Android installation, or save migration tests.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate receipt key: " + key)
        result[key] = value
    return result


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_pair(apk, receipt_path):
    with receipt_path.open(encoding="utf-8") as stream:
        receipt = json.load(stream, object_pairs_hook=unique_object)
    require(isinstance(receipt, dict), "Receipt must be an object")
    require(type(receipt.get("schema")) is int and receipt["schema"] == 2,
            "Unsupported receipt schema")
    for field, size in (("source_commit", 40), ("apk_sha256", 64),
                        ("certificate_sha256", 64)):
        value = receipt.get(field)
        require(isinstance(value, str) and re.fullmatch("[0-9a-f]{" + str(size) + "}", value),
                "Invalid " + field)
    for field in ("apk_bytes", "version_code"):
        value = receipt.get(field)
        require(type(value) is int and value > 0, "Invalid " + field)
    for field in ("package", "version_name", "launch_activity", "label"):
        value = receipt.get(field)
        require(isinstance(value, str) and bool(value.strip()), "Invalid " + field)
    for field in ("run_id", "run_attempt"):
        value = receipt.get(field)
        require(isinstance(value, str) and re.fullmatch("[1-9][0-9]*", value),
                "Invalid " + field)
    event = receipt.get("event")
    require(isinstance(event, str) and bool(event.strip()), "Invalid event")
    require(receipt.get("abis") == ["arm64-v8a"], "Expected ARM64-only APK")
    require(receipt.get("launch_orientation") == "landscape", "Expected landscape launcher")
    count = receipt.get("launcher_verified_pngs")
    require(type(count) is int and count == 12, "Missing launcher verification")
    mode = receipt.get("debug_signing_mode")
    require(mode in ("persistent", "ephemeral"), "Invalid debug signing mode")
    require(mode != "persistent" or receipt.get("event") == "workflow_dispatch",
            "Persistent signing requires manual dispatch")
    require(receipt.get("physical_android_validation") is False,
            "Unexpected physical Android validation claim")
    digest = hashlib.sha256()
    length = 0
    with apk.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
            length += len(block)
    require(length == receipt["apk_bytes"], "APK size differs from receipt")
    require(digest.hexdigest() == receipt["apk_sha256"], "APK SHA-256 differs from receipt")
    return receipt


# Explicit public evidence only. Never copy arbitrary receipt fields or paths.
REPORT_EVIDENCE_FIELDS = (
    "source_commit", "run_id", "run_attempt", "event", "package",
    "version_code", "version_name", "label", "launch_activity",
    "launch_orientation", "abis", "apk_bytes", "apk_sha256",
    "certificate_sha256", "debug_signing_mode",
)


def report_evidence(receipt):
    return {field: list(receipt[field]) if field == "abis" else receipt[field]
            for field in REPORT_EVIDENCE_FIELDS}


def compare(old, new):
    """Compare already verified receipts; metadata checks, not install proof."""
    same_bytes = old["apk_sha256"] == new["apk_sha256"]
    if same_bytes:
        for field in ("apk_bytes", "package", "certificate_sha256", "version_code",
                      "version_name", "label", "launch_activity", "launch_orientation", "abis"):
            require(old[field] == new[field], "Identical APK bytes have contradictory " + field)
    blockers = []
    if old["package"] != new["package"]:
        blockers.append("PACKAGE_CHANGED")
    if old["certificate_sha256"] != new["certificate_sha256"]:
        blockers.append("CERTIFICATE_CHANGED")
    if new["version_code"] < old["version_code"]:
        blockers.append("VERSION_DOWNGRADE")
    return {
        "schema": 1,
        "metadata_compatible": not blockers,
        "blockers": blockers,
        "same_version_code": old["version_code"] == new["version_code"],
        "same_apk_bytes": same_bytes,
        "previous_evidence": report_evidence(old),
        "candidate_evidence": report_evidence(new),
        "previous_source_commit": old["source_commit"],
        "candidate_source_commit": new["source_commit"],
        "previous_version_code": old["version_code"],
        "candidate_version_code": new["version_code"],
        "previous_signing_mode": old["debug_signing_mode"],
        "candidate_signing_mode": new["debug_signing_mode"],
        "physical_installation_verified": False,
        "save_migration_verified": False,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("old-apk", "old-receipt", "new-apk", "new-receipt"):
        parser.add_argument("--" + arg, type=Path, required=True)
    args = parser.parse_args()
    try:
        old = verify_pair(args.old_apk, args.old_receipt)
        new = verify_pair(args.new_apk, args.new_receipt)
        result = compare(old, new)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(2, "Invalid APK/receipt: " + str(exc) + "\n")
    print(json.dumps(result, indent=2))
    return 0 if result["metadata_compatible"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
