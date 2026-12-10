#!/usr/bin/env python3
"""Bind release preflight receipts to completed manual-main CI runs.

This is a provenance gate for same-repository GitHub Actions artifacts.
It is not cryptographic attestation or an installation test.
"""
import argparse
import configparser
import json
from pathlib import Path
import re
import tempfile
import zipfile

from verify_android_debug_identity import build_receipt

WORKFLOW = ".github/workflows/android-debug-apk.yml"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        require(key not in obj, "Duplicate JSON key: " + key)
        obj[key] = value
    return obj


def read_object(path):
    with path.open(encoding="utf-8") as stream:
        data = json.load(stream, object_pairs_hook=unique_object)
    require(isinstance(data, dict), "Expected JSON object")
    return data


def validate_dispatch(ref, previous_id, candidate_id):
    require(ref == "refs/heads/main", "Comparison must be dispatched from main")
    for run_id in (previous_id, candidate_id):
        require(isinstance(run_id, str) and re.fullmatch(r"[1-9][0-9]*", run_id),
                "Expected a positive numeric workflow run ID")
    require(previous_id != candidate_id, "Select two distinct workflow run IDs")


def validate_run(run, expected_id, repository):
    require(re.fullmatch(r"[1-9][0-9]*", expected_id), "Invalid expected run ID")
    require(type(run.get("id")) is int and str(run["id"]) == expected_id,
            "Run ID mismatch")
    require(run.get("path") == WORKFLOW, "Unexpected workflow")
    require(run.get("event") == "workflow_dispatch" and run.get("head_branch") == "main",
            "Only manually dispatched main builds qualify")
    require(run.get("status") == "completed" and run.get("conclusion") == "success",
            "Run did not complete successfully")
    for field in ("repository", "head_repository"):
        info = run.get(field)
        require(isinstance(info, dict) and info.get("full_name") == repository,
                "Unexpected " + field)
    attempt = run.get("run_attempt")
    require(type(attempt) is int and attempt > 0, "Invalid run attempt")
    sha = run.get("head_sha")
    require(isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{40}", sha),
            "Invalid source SHA")
    return {"run_id": expected_id, "run_attempt": str(attempt),
            "source_commit": sha, "event": "workflow_dispatch"}


def validate_receipt(receipt, identity):
    require(type(receipt.get("schema")) is int and receipt["schema"] == 2,
            "Unexpected identity receipt schema")
    for field, expected in identity.items():
        require(receipt.get(field) == expected, "Receipt mismatch: " + field)


def verify_downloaded_apk(apk, receipt, identity, badging, xmltree, cert_text):
    """Rebuild metadata from fresh SDK evidence, not the historical receipt alone.

    The caller must have run apksigner verify and aapt successfully on this APK.
    Launcher PNG and physical device claims are not re-tested by this function.
    """
    validate_receipt(receipt, identity)
    version = receipt.get("version_code")
    require(type(version) is int and version > 0, "Invalid version_code")
    for field in ("package", "version_name", "label"):
        value = receipt.get(field)
        require(isinstance(value, str) and bool(value.strip()), "Invalid " + field)
    preset = configparser.ConfigParser(interpolation=None)
    preset["preset.0.options"] = {
        "package/unique_name": json.dumps(receipt["package"]),
        "package/name": json.dumps(receipt["label"]),
        "version/code": str(version),
        "version/name": json.dumps(receipt["version_name"]),
    }
    env = {
        "GITHUB_EVENT_NAME": identity["event"], "GITHUB_REF": "refs/heads/main",
        "GITHUB_RUN_ID": identity["run_id"], "GITHUB_RUN_ATTEMPT": identity["run_attempt"],
        "TARVOKA_SIGNING_MODE": receipt.get("debug_signing_mode"),
    }
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "receipt-preset.cfg"
        with path.open("w", encoding="utf-8") as stream:
            preset.write(stream)
        actual = build_receipt(apk, path, badging, xmltree, cert_text, env, identity["source_commit"])
    for field in ("package", "version_code", "version_name", "label", "launch_activity",
                  "launch_orientation", "abis", "apk_bytes", "apk_sha256", "certificate_sha256"):
        require(receipt.get(field) == actual[field], "Fresh APK evidence differs: " + field)
    return actual


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validate-dispatch", action="store_true")
    parser.add_argument("--ref")
    parser.add_argument("--previous-id")
    parser.add_argument("--candidate-id")
    parser.add_argument("--run", type=Path)
    parser.add_argument("--expected-id")
    parser.add_argument("--repository")
    parser.add_argument("--receipt", type=Path)
    for option in ("apk", "badging", "xmltree", "certificate"):
        parser.add_argument("--" + option, type=Path)
    args = parser.parse_args()
    if args.validate_dispatch:
        if any(value is not None for value in (args.run, args.expected_id, args.repository,
                   args.receipt, args.apk, args.badging, args.xmltree, args.certificate)):
            parser.error("Dispatch validation cannot be combined with receipt evidence")
        try:
            validate_dispatch(args.ref, args.previous_id, args.candidate_id)
        except ValueError as exc:
            parser.exit(2, "Android comparison dispatch refused: " + str(exc) + "\n")
        print("PASS Android comparison dispatch: main and distinct run IDs")
        return 0
    if not all((args.run, args.expected_id, args.repository)):
        parser.error("--run, --expected-id and --repository are required")
    if any(value is not None for value in (args.ref, args.previous_id, args.candidate_id)):
        parser.error("Dispatch arguments require --validate-dispatch")
    evidence = (args.apk, args.badging, args.xmltree, args.certificate)
    if any(evidence) and (not all(evidence) or args.receipt is None):
        parser.error("Fresh APK evidence requires --receipt and all four evidence arguments")
    try:
        identity = validate_run(read_object(args.run), args.expected_id, args.repository)
        if args.receipt is not None:
            receipt = read_object(args.receipt)
            validate_receipt(receipt, identity)
            if all(evidence):
                verify_downloaded_apk(args.apk, receipt, identity,
                                      args.badging.read_text(encoding="utf-8"),
                                      args.xmltree.read_text(encoding="utf-8"),
                                      args.certificate.read_text(encoding="utf-8"))
    except (OSError, ValueError, TypeError, KeyError, configparser.Error, zipfile.BadZipFile) as exc:
        parser.exit(2, "Android artifact provenance failed: " + str(exc) + "\n")
    if all(evidence):
        print("PASS fresh APK metadata and signer evidence against archived receipt")
    print("PASS Android artifact provenance: run " + identity["run_id"] +
          " attempt " + identity["run_attempt"] + ", commit " + identity["source_commit"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
