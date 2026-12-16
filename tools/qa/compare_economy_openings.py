"""Compare two complete seeded self-play logs, pairing identical map, fog and opener."""
from collections import Counter
from pathlib import Path
import argparse
import json
import re


def parse(path, capped):
    lines = path.read_text(encoding="utf-8").splitlines()
    if any("ERROR:" in line for line in lines) or not any(
            line.startswith("PASS seeded economy:") for line in lines):
        raise ValueError(f"{path}: missing clean completion")
    rows = {}
    for line in lines:
        if not line.startswith("SEEDED_OPENING "):
            continue
        item = json.loads(line.split(" ", 1)[1])
        seed, fog, first = key = item["seed"], item["fog"], item["opener"]
        if key in rows or type(fog) is not bool or type(first) is not int or type(seed) is not int:
            raise ValueError(f"{path}: duplicate or invalid pair {key}")
        if item["capped"] is not capped or seed % 4 != item["map"] or (capped and item["first_orders"] > 3):
            raise ValueError(f"{path}: bad opening {key}")
        if not all(re.fullmatch("[a-f0-9]{64}", item[name]) for name in ("initial_sha256", "final_sha256")):
            raise ValueError(f"{path}: missing state hashes {key}")
        winner = item["winner"]
        expected = "unfinished" if winner == -1 else ("first" if winner == first else "second")
        stops = ("phase_cap", "idle") if winner == -1 else ("relay", "elimination")
        if winner not in (-1, 0, 1) or item["outcome"] != expected or item["stop"] not in stops:
            raise ValueError(f"{path}: inconsistent outcome {key}")
        rows[key] = item
    expected_keys = {(s, f, a) for s in range(426008, 426024) for f in (False, True) for a in (0, 1)}
    if set(rows) != expected_keys:
        raise ValueError(f"{path}: incomplete matrix")
    return rows


def summarize(rows):
    matches = list(rows.values())
    return {
        "games": len(matches),
        "outcomes": Counter(r["outcome"] for r in matches),
        "termination": Counter(r["stop"] for r in matches),
        "replayed_orders": sum(r["replayed"] for r in matches),
        "midgame_restores": sum(r["restored"] for r in matches),
        "by_template": {i: Counter(r["outcome"] for r in matches if r["map"] == i) for i in range(4)},
        "by_visibility": {k: Counter(r["outcome"] for r in matches if r["fog"] == f)
                          for k, f in (("open", False), ("fog", True))},
        "paired_outcomes": Counter(
            " / ".join(rows[s, f, a]["outcome"] for a in (0, 1))
            for s, f, opener in rows if opener == 0),
    }


def compare(legacy, current):
    before, after = parse(legacy, False), parse(current, True)
    if any(before[key]["initial_sha256"] == after[key]["initial_sha256"] for key in before):
        raise ValueError("The opening intervention did not change the starting state")
    return {"legacy": summarize(before), "current": summarize(after),
            "changes": Counter(before[k]["outcome"]+" -> "+after[k]["outcome"] for k in before)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("legacy", type=Path)
    parser.add_argument("current", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(args.legacy, args.current), indent=2, sort_keys=True))
