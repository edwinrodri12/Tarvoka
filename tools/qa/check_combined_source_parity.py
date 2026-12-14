#!/usr/bin/env python3
"""Read-only source convergence gate; exact reviewed blobs, not runtime certification.

Run against an immutable candidate commit in a full Git checkout. A changed
blob requires owner review and a new baseline, not an automatic equivalence
claim. The three merge previews are evidence of file-level reconciliation only.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile

PINS = {
    "M06@66acf4a7": {
        "scripts/ui/M06SubmarineV1.gd": "44626557b6dc3c0121cad10801ada48ec53f6b82",
        "scripts/ui/M06BattleActionsV1.gd": "7dc8d6f7344eb2198d30244ceca35b654f141003",
    },
    "safe@571731d9": {
        "scripts/ui/MobileSafeRect.gd": "4702e09e34196ccd0295d6300bc0a3fccc3cccbf",
        "scripts/ui/MenuSafeLayout.gd": "2db3a210b666395febdf569e0910c542d509d13b",
        "scripts/ui/OverlaySafeLayout.gd": "44daf322d057cfcf0f1d4fa25e88e881d4c1035e",
        "scripts/ui/EmbeddedDialogSafeLayout.gd": "d550924ecaf4e2276e075739c981b857ec3ecd20",
        "scripts/ui/InspectionCardLayout.gd": "009ca222a6391d22097555fc064195349bc6af94",
    },
    "audio@b30e03c0": {
        "scripts/audio/AudioDirector.gd": "d916819716cd2c2af0c529e879e0e21f0a52bb85",
        "scripts/audio/AudioPreferences.gd": "9658be734e956f691f6f0d6e4eb796deb03cd3d5",
        "scripts/audio/AudioPreferencesV2.gd": "84df9a8bd605b70763f61afe728ce857ccee38c0",
        "scripts/audio/AudioSettingsPanel.gd": "4e412c58c8db19e61330f178f7c1d376a808fdce",
        "scripts/audio/CampaignAudioRouter.gd": "46cad060125f3b28643ae40119b801ed9ef32adc",
        "scripts/audio/MainAudioBridge.gd": "04a664c55f8962b037e17b8540176650452ed1ed",
        "scripts/audio/SfxBankV1.gd": "9863b09f096b12220bc6c205172c622d847c3b27",
        "scripts/audio/SfxMixerV1.gd": "3a91a0826da1eca05072ed851d8a2fce516e86a5",
        "scripts/audio/SfxNativeLeaseV1.gd": "c0f712ff5b5bfbcf9fa4adeb6a2b61852d309762",
        "scripts/audio/SfxPlayerV1.gd": "1774acb7b12d7197c1572342a843a5282ded20fc",
        "scripts/audio/SfxProfilesV1.gd": "118ecc892d6ea5ead80ab407f45b2db405c85b3d",
        "scripts/audio/SfxRigClockV1.gd": "eb66e06972bfff2383da21ce565db09758230dbc",
    },
    "atlas@ad67ff1a": {
        "scripts/ui/UnitSpriteAtlas.gd": "4a476b9e2c36409543aab8ce413303bbbac9b573",
    },
    "merge_preview@22672e50": {
        "scripts/ui/Battle3DMapView.gd": "c16036fcd551a226f6c7b62363ca99aef094b1d2",
        "scripts/ui/SettingsHomeScreen.gd": "bb5971a4df84eea679d1509904cc518b7d3fbd51",
        "tests/test_official_brand_menus.gd": "5450358b7c13eb59a654fdecd77f3f2355c29360",
    },
}
UNRESOLVED_OWNER_REVIEW = (
    ".github/workflows/tarvoka-3d-pages.yml",
    "scripts/ui/BastionStudioAdapter.gd",
    "tests/test_a08_production.gd",
    "tools/check_m02_studio.cjs",
)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])


def inspect(repo, commit, pins=PINS):
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError("Require a full immutable 40-hex commit SHA")
    resolved = git(repo, "rev-parse", "--verify", commit + "^{commit}").decode().strip()
    if resolved != commit:
        raise ValueError("Not the requested commit")
    tree = git(repo, "rev-parse", commit + "^{tree}").decode().strip()
    actual = {}
    for line in git(repo, "ls-tree", "-r", "-z", commit).split(b"\0"):
        if not line:
            continue
        meta, path = line.split(b"\t", 1)
        mode, kind, blob = meta.decode().split()
        actual[path.decode("utf-8", "surrogateescape")] = (mode, kind, blob)
    groups = {}
    for group, entries in pins.items():
        exact, missing, changed = [], [], []
        for path, expected in entries.items():
            found = actual.get(path)
            if found is None:
                missing.append(path)
            elif found != ("100644", "blob", expected):
                changed.append({"path": path, "expected": expected, "actual": list(found)})
            else:
                exact.append(path)
        groups[group] = {"exact": exact, "missing": missing, "changed": changed}
    matches = all(not g["missing"] and not g["changed"] for g in groups.values())
    return {"status": "PASS" if matches else "FAIL", "commit": commit, "tree": tree,
            "groups": groups, "owner_review_required": list(UNRESOLVED_OWNER_REVIEW),
            "scope": "Exact source blob parity only; changes require review and repinning",
            "global_merge_certified": False, "runtime_certified": False,
            "production_approved": False}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def self_test():
    with tempfile.TemporaryDirectory() as tmp:
        repo = Path(tmp)
        git(repo, "init", "-q")
        git(repo, "config", "user.email", "qa@example.invalid")
        git(repo, "config", "user.name", "QA fixture")
        p = repo / "probe.gd"
        p.write_text("original\n")
        git(repo, "add", "probe.gd")
        git(repo, "commit", "-qm", "base")
        base = git(repo, "rev-parse", "HEAD").decode().strip()
        blob = git(repo, "rev-parse", "HEAD:probe.gd").decode().strip()
        pins = {"fixture": {"probe.gd": blob}}
        require(inspect(repo, base, pins)["status"] == "PASS", "exact fixture")
        p.write_text("dirty working copy\n")
        require(inspect(repo, base, pins)["status"] == "PASS", "working copy isolation")
        git(repo, "add", "probe.gd")
        git(repo, "commit", "-qm", "changed")
        head = git(repo, "rev-parse", "HEAD").decode().strip()
        require(len(inspect(repo, head, pins)["groups"]["fixture"]["changed"]) == 1, "changed rejected")
        git(repo, "rm", "probe.gd")
        git(repo, "commit", "-qm", "missing")
        head = git(repo, "rev-parse", "HEAD").decode().strip()
        require(inspect(repo, head, pins)["groups"]["fixture"]["missing"] == ["probe.gd"], "missing rejected")
        p.write_text("original\n")
        git(repo, "add", "probe.gd")
        git(repo, "update-index", "--chmod=+x", "probe.gd")
        git(repo, "commit", "-qm", "mode")
        head = git(repo, "rev-parse", "HEAD").decode().strip()
        require(inspect(repo, head, pins)["status"] == "FAIL", "wrong mode rejected")
        try:
            inspect(repo, "HEAD", pins)
        except ValueError:
            pass
        else:
            raise RuntimeError("mutable ref accepted")
        require(sum(map(len, PINS.values())) == 23, "pin count")
        require(len({p for g in PINS.values() for p in g}) == 23, "duplicate pins")
    print("PASS 6 source convergence fixture cases; 23 distinct reviewed paths")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path("."))
    parser.add_argument("--commit")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return 0
    if not args.commit:
        parser.error("--commit is required")
    report = inspect(args.repo, args.commit)
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
