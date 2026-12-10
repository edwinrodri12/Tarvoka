#!/usr/bin/env python3
"""Bind release preflight receipts to completed manual-main CI runs.

This is a provenance gate for same-repository GitHub Actions artifacts.
It is not cryptographic attestation or an installation test.
"""
import argparse
import json
from pathlib import Path
import re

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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", type=Path, required=True)
    parser.add_argument("--expected-id", required=True)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args()
    try:
        identity = validate_run(read_object(args.run), args.expected_id, args.repository)
        if args.receipt is not None:
            validate_receipt(read_object(args.receipt), identity)
    except (OSError, ValueError, TypeError, KeyError) as exc:
        parser.exit(2, "Android artifact provenance failed: " + str(exc) + "\n")
    print("PASS Android artifact provenance: run " + identity["run_id"] +
          " attempt " + identity["run_attempt"] + ", commit " + identity["source_commit"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
