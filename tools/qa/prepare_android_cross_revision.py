#!/usr/bin/env python3
"""Prepare independent historical/current Godot checkouts for migration QA.

Only the disposable QA entry scene, icon and package settings are modified.
The storage, codec, battle rules and preferences remain original in each tree.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

BASELINE = "02a385a37ba5cfc8c756a7c9b329e92f8c637623"
ICON = "assets/branding/tarvoka_emblem_fictional_planet_512.webp"
QA_ICON = "qa_android_update/icon.webp"
CORE = (
    "scripts/core/SaveStore.gd",
    "scripts/core/SaveCodec.gd",
    "scripts/core/BattleSession.gd",
    "scripts/ui/DisplayPreferences.gd",
)
BASELINE_BLOBS = {
    CORE[0]: "5e1bc1e951cc4d6cbef9bfc79302dcfe10ab5189",
    CORE[1]: "1c6e0be44bfff258665ce355bb8639ee924e64db",
    CORE[2]: "ff48bcaae216cb28b880e0990c6cc2f1585bd90e",
    CORE[3]: "1b28332b690002a650e2d9cda26fd1e640d6a5e5",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def replace_exact(path, pairs):
    source = path.read_text(encoding="utf-8")
    for old, new in pairs:
        require(source.count(old) == 1, f"Expected one anchor in {path}: {old}")
        source = source.replace(old, new)
    path.write_text(source, encoding="utf-8")


def source_identity(root, require_clean=True):
    commit = git(root, "rev-parse", "HEAD")
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "Invalid commit")
    if require_clean:
        require(not git(root, "status", "--porcelain", "--untracked-files=no"),
                "Expected clean tracked source tree")
    files = {}
    for name in CORE:
        path = root / name
        blob = git(root, "rev-parse", "HEAD:" + name)
        require(git(root, "hash-object", str(path.resolve())) == blob, name + " differs from commit")
        files[name] = {"git_blob": blob, "sha256": sha256(path)}
    return {"commit": commit, "files": files}


def prepare(previous, candidate, receipt):
    require(previous.resolve() != candidate.resolve(), "Use separate checkouts")
    old, new = source_identity(previous), source_identity(candidate)
    require(old["commit"] == BASELINE, "Unexpected historical revision")
    require(new["commit"] != BASELINE, "Not a cross-revision test")
    require({k: v["git_blob"] for k, v in old["files"].items()} == BASELINE_BLOBS,
            "Historical storage authority changed")
    changed = [name for name in CORE if old["files"][name]["git_blob"] != new["files"][name]["git_blob"]]
    require(all(name in changed for name in CORE[:3]), "Expected historical differences in storage, codec and rules")
    runner = candidate / "tests/android_update_persistence/runner.gd"
    scene = candidate / "tests/android_update_persistence/runner.tscn"
    icon = candidate / ICON
    icon_blob = git(candidate, "rev-parse", "HEAD:" + ICON)
    require(git(candidate, "hash-object", str(icon.resolve())) == icon_blob, "Candidate icon differs from commit")
    require(icon.stat().st_size > 0, "Missing QA icon")
    icon_bytes = icon.read_bytes()
    for phase, root, identity in ((1, previous, old), (2, candidate, new)):
        dest = root / "qa_android_update"
        dest.mkdir()
        (dest / "runner.gd").write_bytes(runner.read_bytes())
        (dest / "runner.tscn").write_bytes(scene.read_bytes())
        replace_exact(dest / "runner.gd", [
            ("const BUILD_PHASE := 1", f"const BUILD_PHASE := {phase}"),
            ('const SOURCE_COMMIT := "same-revision-qa"', f'const SOURCE_COMMIT := "{identity["commit"]}"'),
        ])
        (root / QA_ICON).write_bytes(icon_bytes)
        replace_exact(root / "project.godot", [
            ('run/main_scene="res://scenes/Main.tscn"', 'run/main_scene="res://qa_android_update/runner.tscn"'),
        ])
        # Historical project.godot predates the launcher icon requirement.
        # Set the same tracked candidate icon in both disposable QA trees.
        project = root / "project.godot"
        config = project.read_text(encoding="utf-8")
        icons = re.findall(r'^config/icon=.*$', config, re.M)
        require(len(icons) <= 1, "Ambiguous project icon")
        line = 'config/icon="res://' + QA_ICON + '"'
        if icons:
            replace_exact(project, [(icons[0], line)])
        else:
            replace_exact(project, [('[application]\n', '[application]\n' + line + '\n')])
        identity["qa_icon_sha256"] = sha256(root / QA_ICON)
        replace_exact(root / "export_presets.cfg", [
            ("architectures/x86_64=false", "architectures/x86_64=true"),
            ("architectures/arm64-v8a=true", "architectures/arm64-v8a=false"),
            ('package/unique_name="com.edwinrodri12.tarvoka"', 'package/unique_name="com.edwinrodri12.tarvoka.updateqa"'),
            ('package/name="TARVOKA"', 'package/name="TARVOKA Update QA"'),
            ("version/code=1", f"version/code={phase}"),
            ('version/name="0.1.0"', f'version/name="0.1.{phase - 1}"'),
        ])
        for name, evidence in identity["files"].items():
            require(sha256(root / name) == evidence["sha256"], name + " was altered by QA preparation")
        identity["runner_sha256"] = sha256(dest / "runner.gd")
    receipt.parent.mkdir(parents=True, exist_ok=True)
    receipt.write_text(json.dumps({"schema": 1, "previous": old, "candidate": new,
                                  "changed_core_files": changed}, indent=2) + "\n")
    print("PASS distinct checkout preparation:", old["commit"], "->", new["commit"])


def verify(receipt, evidence_dir, previous, candidate):
    identity = json.loads(receipt.read_text())
    require(type(identity["schema"]) is int and identity["schema"] == 1, "Invalid source evidence")
    require(previous.resolve() != candidate.resolve(), "Use separate checkouts")
    old, new = identity["previous"], identity["candidate"]
    require(old["commit"] == BASELINE, "Wrong historical source")
    require(new["commit"] != BASELINE, "Same source")
    require({name: row["git_blob"] for name, row in old["files"].items()} == BASELINE_BLOBS,
            "Historical storage authority changed")
    changed = [name for name in CORE if old["files"][name]["git_blob"] != new["files"][name]["git_blob"]]
    require(identity["changed_core_files"] == changed and all(name in changed for name in CORE[:3]),
            "Unexpected cross-revision core evidence")
    for root, source in ((previous, old), (candidate, new)):
        actual = source_identity(root, require_clean=False)
        require(actual == {"commit": source["commit"], "files": source["files"]},
                "Source tree differs from prepared evidence")
        require(sha256(root / "qa_android_update/runner.gd") == source["runner_sha256"],
                "Runtime harness differs from prepared evidence")
        require(sha256(root / QA_ICON) == source["qa_icon_sha256"] == sha256(candidate / ICON),
                "QA icon differs from prepared evidence")
    for stage, role, phase in (("seed", "previous", 1), ("upgrade", "candidate", 2),
                              ("relaunch", "candidate", 2)):
        runtime = json.loads((evidence_dir / f"{stage}-receipt.json").read_text())
        require(runtime["source_commit"] == identity[role]["commit"], stage + " runtime source mismatch")
        require(type(runtime["schema"]) is int and runtime["schema"] == 1 and runtime["stage"] == stage and
                type(runtime["build_phase"]) is int and runtime["build_phase"] == phase and runtime["status"] == "PASS" and
                runtime["runtime_os"] == "Android" and runtime["android_feature"] is True and
                runtime["physical_phone"] is False and runtime["failures"] == [], stage + " runtime receipt invalid")
    print("PASS Android cross-revision migration: historical and candidate runtime source commits verified")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    prep = sub.add_parser("prepare")
    prep.add_argument("previous", type=Path)
    prep.add_argument("candidate", type=Path)
    prep.add_argument("receipt", type=Path)
    check = sub.add_parser("verify")
    check.add_argument("receipt", type=Path)
    check.add_argument("evidence_dir", type=Path)
    check.add_argument("previous", type=Path)
    check.add_argument("candidate", type=Path)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.previous, args.candidate, args.receipt)
    else:
        verify(args.receipt, args.evidence_dir, args.previous, args.candidate)


if __name__ == "__main__":
    main()
, config, re.M)
        require(len(icons) <= 1, "Ambiguous project icon")
        line = 'config/icon="res://' + QA_ICON + '"'
        if icons:
            replace_exact(project, [(icons[0], line)])
        else:
            replace_exact(project, [('[application]\n', '[application]\n' + line + '\n')])
        identity["qa_icon_sha256"] = sha256(root / QA_ICON)
        replace_exact(root / "export_presets.cfg", [
            ("architectures/x86_64=false", "architectures/x86_64=true"),
            ("architectures/arm64-v8a=true", "architectures/arm64-v8a=false"),
            ('package/unique_name="com.edwinrodri12.tarvoka"', 'package/unique_name="com.edwinrodri12.tarvoka.updateqa"'),
            ('package/name="TARVOKA"', 'package/name="TARVOKA Update QA"'),
            ("version/code=1", f"version/code={phase}"),
            ('version/name="0.1.0"', f'version/name="0.1.{phase - 1}"'),
        ])
        for name, evidence in identity["files"].items():
            require(sha256(root / name) == evidence["sha256"], name + " was altered by QA preparation")
        identity["runner_sha256"] = sha256(dest / "runner.gd")
    receipt.parent.mkdir(parents=True, exist_ok=True)
    receipt.write_text(json.dumps({"schema": 1, "previous": old, "candidate": new,
                                  "changed_core_files": changed}, indent=2) + "\n")
    print("PASS distinct checkout preparation:", old["commit"], "->", new["commit"])


def verify(receipt, evidence_dir, previous, candidate):
    identity = json.loads(receipt.read_text())
    require(type(identity["schema"]) is int and identity["schema"] == 1, "Invalid source evidence")
    require(previous.resolve() != candidate.resolve(), "Use separate checkouts")
    old, new = identity["previous"], identity["candidate"]
    require(old["commit"] == BASELINE, "Wrong historical source")
    require(new["commit"] != BASELINE, "Same source")
    require({name: row["git_blob"] for name, row in old["files"].items()} == BASELINE_BLOBS,
            "Historical storage authority changed")
    changed = [name for name in CORE if old["files"][name]["git_blob"] != new["files"][name]["git_blob"]]
    require(identity["changed_core_files"] == changed and all(name in changed for name in CORE[:3]),
            "Unexpected cross-revision core evidence")
    for root, source in ((previous, old), (candidate, new)):
        actual = source_identity(root, require_clean=False)
        require(actual == {"commit": source["commit"], "files": source["files"]},
                "Source tree differs from prepared evidence")
        require(sha256(root / "qa_android_update/runner.gd") == source["runner_sha256"],
                "Runtime harness differs from prepared evidence")
    for stage, role, phase in (("seed", "previous", 1), ("upgrade", "candidate", 2),
                              ("relaunch", "candidate", 2)):
        runtime = json.loads((evidence_dir / f"{stage}-receipt.json").read_text())
        require(runtime["source_commit"] == identity[role]["commit"], stage + " runtime source mismatch")
        require(type(runtime["schema"]) is int and runtime["schema"] == 1 and runtime["stage"] == stage and
                type(runtime["build_phase"]) is int and runtime["build_phase"] == phase and runtime["status"] == "PASS" and
                runtime["runtime_os"] == "Android" and runtime["android_feature"] is True and
                runtime["physical_phone"] is False and runtime["failures"] == [], stage + " runtime receipt invalid")
    print("PASS Android cross-revision migration: historical and candidate runtime source commits verified")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    prep = sub.add_parser("prepare")
    prep.add_argument("previous", type=Path)
    prep.add_argument("candidate", type=Path)
    prep.add_argument("receipt", type=Path)
    check = sub.add_parser("verify")
    check.add_argument("receipt", type=Path)
    check.add_argument("evidence_dir", type=Path)
    check.add_argument("previous", type=Path)
    check.add_argument("candidate", type=Path)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.previous, args.candidate, args.receipt)
    else:
        verify(args.receipt, args.evidence_dir, args.previous, args.candidate)


if __name__ == "__main__":
    main()
