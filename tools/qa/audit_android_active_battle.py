#!/usr/bin/env python3
"""Replay archived active-battle evidence without ADB or a new APK export.

Checks consistency/provenance of this workflow's files, not cryptographic
attestation of an untrusted runner or physical-device certification.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image

import android_active_battle_lifecycle as qa
from android_battle_network import audit_network
import android_battle_focus as focus_proof
import android_battle_startup as startup_proof
from android_qa_focus import background_component, foreground_component
from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction

APK = "TARVOKA-playable-emulator-qa.apk"
STAGES = {
    "launch": (None, False),
    "battle-initial": ("launch", True),
    "battle-first": ("launch", True),
    "command": ("battle-first", True),
    "battle-saved": ("launch", True),
    "battle-resumed": ("battle-saved", False),
    "battle-second": ("launch", True),
    "cold-home": ("launch", False),
    "battle-cold": ("cold-home", True),
    "battle-third": ("cold-home", True),
}
SAVES = {
    "first": ("first-auto", "after_first"),
    "manual": ("first-manual", "after_first"),
    "second": ("second-auto", "after_second"),
    "third": ("third-auto", "after_third"),
}
CHECKPOINTS = {
    "resume-auto": "first",
    "resume-manual": "manual",
    "second-manual": "manual",
    "cold-auto": "second",
    "cold-manual": "manual",
    "third-manual": "manual",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def read(path):
    return path.read_text(encoding="utf-8").strip()


def load(path):
    return json.loads(read(path))


def verified_trace(root, stage, expected_pid, reference, changed, *, require_hashes=False):
    rows = load(root / (stage + "-trace.json"))
    require(isinstance(rows, list) and 2 <= len(rows) <= 25, "Bad trace length: " + stage)
    require(all(isinstance(row, dict) and row.get("file") == f"{stage}-attempt-{i:02d}.png"
                and row.get("pid") == expected_pid for i, row in enumerate(rows, 1)),
            "Trace filename/PID mismatch: " + stage)
    require({p.name for p in root.glob(stage + "-attempt-*.png")} == {r["file"] for r in rows},
            "Trace capture inventory mismatch: " + stage)
    modern = require_hashes or any("capture_sha256" in row for row in rows)
    streak = 0
    for i, row in enumerate(rows, 1):
        path = root / row["file"]
        if modern:
            require(row.get("capture_sha256") == digest(path), "Trace capture digest mismatch: " + stage)
        require(row.get("status") in ("READY", "REJECT"), "Invalid frame status: " + stage)
        # Replay every attempt, including rejected captures. A corrupt PNG
        # may legitimately be rejected; its bytes must still be archived.
        try:
            evidence = inspect(path)
            require((evidence["width"], evidence["height"]) == (2280,1080), "Unexpected physical viewport")
            marks = qa.surface_evidence(path)
            qa.require_surface(stage, marks)
            delta = difference_fraction(reference, path) if reference else None
            if reference:
                require(delta >= .15 if changed else delta <= .15, "Wrong transition: " + stage)
            hud = qa.command_hud_clear(reference,path) if stage == "command" else None
        except (ValueError, OSError, RuntimeError) as exc:
            require(row["status"] == "REJECT", "Accepted frame failed replay: " + str(exc))
            require(isinstance(row.get("reason"), str) and bool(row["reason"].strip())
                    and not {"evidence", "delta", "hud_clear"}.intersection(row),
                    "Invalid rejected frame receipt: " + stage)
            streak = 0
        else:
            require(row["status"] == "READY" and "reason" not in row,
                    "Rejected frame passed replay: " + stage)
            require(evidence == row.get("evidence"), "Frame evidence mismatch: " + stage)
            require(marks == row.get("surface"), "Surface evidence mismatch: " + stage)
            require(delta == row.get("delta"), "Image delta mismatch: " + stage)
            if stage == "command":
                require(hud == row.get("hud_clear"), "Command HUD evidence mismatch")
            streak += 1
            require(streak < 2 or i == len(rows), "Trace continued after acceptance: " + stage)
    require(streak == 2, "Missing two accepted frames: " + stage)
    final = root / (stage + ".png")
    require(digest(final) == rows[-1]["evidence"]["sha256"], "Final frame does not match trace: " + stage)
    return dict(sha256=digest(final), samples=len(rows), delta=rows[-1]["delta"])


def expect_frame_focus(expected, root, stage, samples, pid, *, require_after=False):
    # New captures require both sampled boundaries. Historical reports have
    # only the before and accepted records and retain their original counts.
    after = require_after or bool(list(root.glob(f"focus-{stage}-attempt-*-after.json")))
    for i in range(1, samples+1):
        expected[f"focus-{stage}-attempt-{i:02d}.json"] = pid
        if after:
            expected[f"focus-{stage}-attempt-{i:02d}-after.json"] = pid
    expected[f"focus-{stage}-accepted.json"] = pid


def audit(checkout, apk_dir, active, network_mode="normal", *, require_terminal=False, expected_sdk="33"):
    require(expected_sdk in ("33","36"),"Unexpected QA SDK")
    if expected_sdk=="36":require(require_terminal,"API36 requires terminal evidence")
    require(re.fullmatch(r"[0-9a-f]{40}",checkout), "Full checkout SHA required")
    for name in ("source_commit.txt","main-source.sha256","apk.sha256",
                 "battle-reference.sha256","battle-reference.json"):
        require((apk_dir / name).read_bytes() == (active / name).read_bytes(),
                "Shared artifact mismatch: " + name)
    require(read(active / "source_commit.txt") == checkout, "Wrong checkout")
    apk_sha = digest(apk_dir / APK)
    require(read(apk_dir / "apk.sha256").split() == [apk_sha,APK], "APK digest mismatch")
    ref_sha = digest(active / "battle-reference.json")
    require(read(active / "battle-reference.sha256").split() == [ref_sha,"battle-reference.json"],
            "Reference digest mismatch")
    ref = qa.load_reference(active / "battle-reference.json")
    root = active / "android"
    receipt = load(root / "active-battle-receipt.json")
    schema = receipt["schema"]
    require(type(schema) is int and schema in (5,6) and (schema == 6 or not require_terminal),
            "Required active battle terminal evidence missing")
    require(receipt["status"] == "PASS"
            and receipt["physical_phone"] is False and receipt["apk_sha256"] == apk_sha,
            "Invalid active battle receipt")
    network = audit_network(root, receipt["network"], network_mode)
    original, cold = receipt["original_pid"],receipt["cold_pid"]
    require(all(re.fullmatch(r"[1-9][0-9]*",p) for p in (original,cold))
            and original != cold, "Invalid process transition")
    require("1" in read(root / "device-qemu.txt").splitlines()
            and "x86_64" in read(root / "device-abis.txt").split(",")
            and read(root / "device-sdk.txt") == expected_sdk, "Not expected emulator")
    if expected_sdk=="36":require(read(root/"navigation-mode.txt")=="2","Wrong gesture navigation mode")
    require("package:" + qa.PKG not in read(root / "initial-packages.txt").splitlines()
            and "Success" in read(root / "install.txt").splitlines()
            and read(root / "launcher.txt").startswith(qa.PKG + "/"), "Install/launcher evidence mismatch")
    require(not (root/"startup-broadcast-failure.json").exists(),"Startup broadcast failure evidence present")
    startup=root/"startup-preflight.json"
    require(digest(startup)==receipt["startup_sha256"],"Startup evidence hash mismatch")
    startup_proof.validate_startup(load(startup),qa.PKG,expected_sdk)
    startup_proof.validate_launches(root,original,cold)
    saved = {}
    for key,(filename,state) in SAVES.items():
        raw = (root / (filename + ".json")).read_bytes()
        require(0 < len(raw) <= 262144 and json.loads(raw) == ref[state],
                "Saved state differs from Godot reference: " + key)
        saved[key] = hashlib.sha256(raw).hexdigest()
    require(saved == receipt["saves"] and saved["first"] == saved["manual"]
            and len({saved[k] for k in ("first","second","third")}) == 3,
            "Save identity/advancement mismatch")
    checks = {name:digest(root / (name + ".json")) for name in CHECKPOINTS}
    require(checks == receipt["checkpoints"] and
            all(checks[name] == saved[key] for name,key in CHECKPOINTS.items()),
            "Checkpoint bytes changed during resume/restore")
    require({p.name for p in root.glob("*-trace.json")} ==
            {stage + "-trace.json" for stage in STAGES}, "Trace inventory mismatch")
    frames = {}
    expected_focus = {}
    for stage,(reference,changed) in STAGES.items():
        pid = cold if stage in ("cold-home","battle-cold","battle-third") else original
        frames[stage] = verified_trace(root,stage,pid,
                                        root / (reference + ".png") if reference else None,changed,
                                        require_hashes=(schema == 6))
        expect_frame_focus(expected_focus,root,stage,frames[stage]["samples"],pid,
                           require_after=(schema == 6))
    require({p.name for p in root.glob("*-tap.json")} ==
            {name + "-tap.json" for name in qa.POINTS}, "Tap inventory mismatch")
    for name,point in ref["points"].items():
        tap = load(root / (name + "-tap.json"))
        expected = list(qa.physical_point(name,point,expected_sdk))
        require(tap == dict(control=name,desktop_normalized=point,physical=expected,
                            pid=cold if name in ("home_relaunch","end_relaunch") else original),
                "Tap identity mismatch: " + name)
        for suffix in ("before","after"):
            expected_focus[f"focus-tap-{name}-{suffix}.json"] = tap["pid"]
            with Image.open(root / f"{name}-{suffix}-tap.png") as im:
                require(im.format == "PNG" and im.size == (2280,1080), "Invalid tap image: " + name)
                im.verify()
    if schema == 6:
        expected_focus["focus-final.json"] = cold
    focus_count = focus_proof.audit(root,receipt["focus"],expected_focus,qa.PKG)
    background_component(read(root / "background-activities.txt"))
    if schema == 6:
        require(receipt["terminal_evidence"] == qa.terminal_receipt(root), "Terminal evidence digest mismatch")
        require(read(root / "background-pid.txt") == original, "Background PID mismatch")
        qa.validate_stopped(root)
        final = load(root / "focus-final.json")
        require(foreground_component(final["activities"], final["windows"]) == read(root / "launcher.txt"),
                "Final battle foreground activity changed")
    require(not any(qa.PKG in line and re.search(r"am_crash|am_anr",line)
                    for line in read(root / "events.txt").splitlines()), "Game crash/ANR recorded")
    require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",
                          read(root / "final-logcat.txt")), "Runtime error recorded")
    return dict(schema=1,status="PASS",checkout=checkout,apk_sha256=apk_sha,
                reference_sha256=ref_sha,original_pid=original,cold_pid=cold,
                saves=saved,checkpoints=checks,frames=frames,taps=len(qa.POINTS),network=network,focus_samples=focus_count,
                scope="Archived active battle consistency; Android x86_64 emulator only")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout")
    parser.add_argument("apk_dir",type=Path)
    parser.add_argument("active",type=Path)
    parser.add_argument("--network-mode", choices=("normal", "offline"), default="normal")
    parser.add_argument("--require-terminal", action="store_true", help="Require new schema 6; reject historical receipts")
    parser.add_argument("--expected-sdk", choices=("33","36"), default="33")
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.checkout,args.apk_dir,args.active,args.network_mode,
                               require_terminal=args.require_terminal,expected_sdk=args.expected_sdk),indent=2))
    except (ValueError,OSError,KeyError,TypeError,IndexError) as exc:
        parser.exit(1,"Active battle evidence audit failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
