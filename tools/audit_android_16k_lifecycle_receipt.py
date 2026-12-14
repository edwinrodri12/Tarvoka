#!/usr/bin/env python3
"""Read-only replay of schema-2 lab receipts; no ADB or certification of hardware."""
import argparse
import hashlib
import json
from pathlib import Path
import re

from collect_android_16k_lifecycle import (
    CANDIDATE, PACKAGE, FATAL_PATTERN, canonical_component,
    foreground_component, png_dimensions, require,
)

HEX = re.compile(r"[0-9a-f]{64}")
STAGES = ["cold-launch", "resume-1", "resume-2", "resume-3"]


def exact_keys(obj, keys, label):
    require(isinstance(obj, dict) and set(obj) == set(keys), "Invalid " + label + " fields")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def audit(root):
    root = Path(root)
    require(root.is_dir() and not root.is_symlink(), "Invalid evidence directory")
    consumed = set()

    def read(name, limit=32 * 1024 * 1024):
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit,
                "Missing or unsafe evidence file: " + name)
        consumed.add(name)
        return path.read_bytes()

    receipt = json.loads(read("receipt.json", 1024 * 1024))
    exact_keys(receipt, ("scope", "schema", "device", "stages", "backgrounds", "pre_home",
                        "same_pid_three_resumes", "no_fatal_patterns_observed",
                        "visual_review_required", "linker_mode_certified",
                        "runtime_certified", "serial_sha256"), "receipt")
    require(receipt["schema"] == 2 and receipt["scope"] == "lab_start_resume_evidence_only",
            "Unsupported receipt schema or scope")
    require(isinstance(receipt["serial_sha256"], str) and HEX.fullmatch(receipt["serial_sha256"]),
            "Invalid serial digest")
    device = receipt["device"]
    exact_keys(device, ("sdk", "user", "component", "apk_sha256", "shell_page_size"), "device")
    require(type(device["sdk"]) is int and device["sdk"] >= 35 and device["shell_page_size"] == 16384
            and device["apk_sha256"] == CANDIDATE and isinstance(device["user"], str)
            and re.fullmatch(r"[0-9]+", device["user"]) and isinstance(device["component"], str)
            and re.fullmatch(re.escape(PACKAGE) + r"/[A-Za-z0-9_.$]+", device["component"]),
            "Wrong laboratory identity")
    component = canonical_component(device["component"])
    stages = receipt["stages"]
    backgrounds = receipt["backgrounds"]
    pre_home = receipt["pre_home"]
    require(isinstance(stages, list) and len(stages) == 4 and isinstance(backgrounds, list)
            and len(backgrounds) == 3 and isinstance(pre_home, list) and len(pre_home) == 3, "Incorrect lifecycle evidence matrix")
    require(isinstance(stages[0], dict), "Invalid initial stage")
    expected_pid = stages[0].get("pid")
    require(isinstance(expected_pid, str) and re.fullmatch(r"[1-9][0-9]*", expected_pid),
            "Invalid process identity")

    def boundary(label, obj, foreground):
        exact_keys(obj, ("component", "files"), "boundary")
        exact_keys(obj["files"], ("pid", "activities", "displays"), "boundary files")
        data = {}
        for kind, expected in obj["files"].items():
            raw = read(label + "-" + kind + ".txt")
            require(digest(raw) == expected, "Boundary digest mismatch: " + label)
            data[kind] = raw.decode("utf-8").strip()
        require(data["pid"] == expected_pid, "Boundary PID changed: " + label)
        observed = foreground_component(data["activities"], data["displays"])
        require(observed == obj["component"], "Boundary component receipt mismatch: " + label)
        require((observed == component) if foreground else observed.split("/", 1)[0] != PACKAGE,
                "Incorrect foreground state: " + label)

    fatal_stages = []
    hashes = []
    for name, row in zip(STAGES, stages):
        exact_keys(row, ("stage", "pid", "png_sha256", "png_dimensions", "before", "after",
                         "log_sha256", "fatal_pattern_observed"), "stage")
        require(row["stage"] == name and row["pid"] == expected_pid, "Wrong stage or PID")
        boundary(name + "-before", row["before"], True)
        boundary(name + "-after", row["after"], True)
        png = read(name + ".png", 64 * 1024 * 1024)
        require(digest(png) == row["png_sha256"] and list(png_dimensions(png)) == row["png_dimensions"],
                "Screenshot identity mismatch: " + name)
        hashes.append(row["png_sha256"])
        log = read(name + "-process.log")
        require(digest(log) == row["log_sha256"], "Log identity mismatch: " + name)
        fatal = bool(FATAL_PATTERN.search(log.decode("utf-8")))
        require(row["fatal_pattern_observed"] is fatal, "Fatal status mismatch: " + name)
        if fatal:
            fatal_stages.append(name)
    for i, row in enumerate(pre_home, 1):
        boundary("pre-home-" + str(i), row, True)
    for i, row in enumerate(backgrounds, 1):
        boundary("background-" + str(i), row, False)
    require(receipt["same_pid_three_resumes"] is True
            and receipt["no_fatal_patterns_observed"] is (not fatal_stages)
            and receipt["visual_review_required"] is True
            and receipt["linker_mode_certified"] is False and receipt["runtime_certified"] is False,
            "Unsupported certification claim or inconsistent summary")
    require({p.name for p in root.iterdir()} == consumed, "Unexpected evidence inventory")
    return {"scope": "archived_lab_evidence_consistency_only", "receipt_sha256": digest(read("receipt.json", 1024 * 1024)),
            "files_verified": len(consumed), "stages_verified": 4, "boundaries_verified": 14,
            "same_pid_three_resumes": True, "fatal_stages": fatal_stages,
            "evidence_pass": not fatal_stages, "distinct_screenshot_hashes": len(set(hashes)),
            "visual_review_required": True, "linker_mode_certified": False, "runtime_certified": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("directory", type=Path)
    a = p.parse_args()
    try:
        result = audit(a.directory)
        print(json.dumps(result, indent=2))
        return 0 if result["evidence_pass"] else 1
    except (OSError, ValueError, TypeError, KeyError, UnicodeError) as e:
        p.exit(2, "Laboratory receipt replay blocked: " + str(e) + "\n")


if __name__ == "__main__":
    raise SystemExit(main())
