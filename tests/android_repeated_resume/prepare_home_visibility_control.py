"""Apply one visibility-only experiment to the exact disposable Main snapshot."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

SNAPSHOT = "ba571f4a4837ab051aa504f74c190a21f4ecd85e"
MAIN = "scripts/ui/Main.gd"
BLOB = "ce2bb9084030dd544bf15d7249e39ffe30320400"
ANCHOR = "    add_child(home_menu)\n    home_menu.continue_requested.connect(_continue_from_home)"
INSERT = """    add_child(home_menu)
    # QA-only control: avoid submitting the opaque HomeMenu's occluded board.
    # Visibility only; processing, game state, and save behavior are unchanged.
    home_menu.visibility_changed.connect(func(): main_layout.visible = not home_menu.visible)
    main_layout.visible = not home_menu.visible
    home_menu.continue_requested.connect(_continue_from_home)"""


def require(ok, message):
    if not ok:
        raise ValueError(message)


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def patch_text(source):
    require(source.count(ANCHOR) == 1, "Unexpected Main anchor")
    require("home_menu.visibility_changed.connect" not in source, "Already instrumented")
    return source.replace(ANCHOR, INSERT)


def prepare(root, evidence):
    require(git(root, "rev-parse", "HEAD") == SNAPSHOT, "Wrong historical snapshot")
    require(not git(root, "status", "--porcelain", "--untracked-files=no"),
            "Expected clean tracked snapshot")
    path = root / MAIN
    require(git(root, "hash-object", MAIN) == BLOB, "Unexpected original Main blob")
    original = path.read_bytes()
    modified = patch_text(original.decode("utf-8")).encode("utf-8")
    path.write_bytes(modified)
    require(git(root, "diff", "--name-only").splitlines() == [MAIN],
            "Unexpected tracked changes")
    evidence.parent.mkdir(parents=True, exist_ok=True)
    evidence.write_text(json.dumps({
        "schema": 1, "snapshot": SNAPSHOT, "original_main_git_blob": BLOB,
        "original_main_sha256": sha256(original),
        "modified_main_sha256": sha256(modified),
        "modified_main_git_blob": git(root, "hash-object", MAIN),
        "scope": "disposable QA visibility signal only; no diagnostic autoload or polling",
    }, indent=2) + "\n")
    print("PASS exact Main visibility experiment prepared")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("evidence", type=Path)
    args = parser.parse_args()
    prepare(args.root, args.evidence)
