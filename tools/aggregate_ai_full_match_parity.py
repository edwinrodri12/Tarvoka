#!/usr/bin/env python3
"""Compare deterministic behavior across completed relay league versions."""
import argparse
from collections import Counter
import json
from pathlib import Path

FIXTURES = {
    "original": ((0, 1, 2), 0, "10x8", "clear"),
    "compact_new": ((0,), 48271, "10x8", "clear"),
    "medium_new": ((0,), 91357, "24x18", "rain"),
    "large_new": ((0,), 71839, "40x30", "snow"),
}
RUNTIME = {"cpu_us", "max_step_us"}
FIELDS = {
    "fixture", "map", "dims", "seed", "weather", "fog", "first",
    "adapted_side", "initial_sha256", "final_sha256", "winner", "outcome",
    "stop", "phases", "actions", "retreats", "attacks", "cpu_us",
    "max_step_us", "purchases", "spend", "urgent_relays", "opening_trace",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(value, length):
    return isinstance(value, str) and len(value) == length and all(c in "0123456789abcdef" for c in value)


def expected_keys():
    return {(fixture, map_id, fog, first, adapted)
            for fixture, (maps, _, _, _) in FIXTURES.items()
            for map_id in maps for fog in (False, True)
            for first in (0, 1) for adapted in (0, 1)}


def read_league(root, commit):
    require(digest(commit, 40), "invalid source commit")
    folders = {p.name for p in root.iterdir() if p.is_dir() and p.name.startswith("relay-candidate-")}
    require(folders == {"relay-candidate-" + f for f in FIXTURES}, "missing/extra fixture artifact")
    records = {}
    for fixture, (maps, seed, dims, weather) in FIXTURES.items():
        folder = root / ("relay-candidate-" + fixture)
        require((folder / "commit.txt").read_text().strip() == commit, "wrong source commit")
        rows = [json.loads(line) for line in (folder / "games.jsonl").read_text().splitlines() if line.strip()]
        require(len(rows) == len(maps) * 8, "wrong fixture row count: " + fixture)
        for r in rows:
            require(set(r) == FIELDS, "unexpected record fields")
            require(r["fixture"] == fixture and type(r["map"]) is int and r["map"] in maps
                    and r["seed"] == seed and r["dims"] == dims and r["weather"] == weather, "wrong fixture identity")
            require(type(r["fog"]) is bool and type(r["first"]) is int and r["first"] in (0, 1)
                    and type(r["adapted_side"]) is int and r["adapted_side"] in (0, 1), "wrong faction/fog")
            key = (fixture, r["map"], r["fog"], r["first"], r["adapted_side"])
            require(key not in records, "duplicate record: " + str(key))
            require(all(digest(r[k], 64) for k in ("initial_sha256", "final_sha256")), "invalid save digest")
            winner = r["winner"]
            require(type(winner) is int and winner in (-1, 0, 1), "invalid winner")
            expected = "censored" if winner == -1 else ("adapted_win" if winner == r["adapted_side"] else "baseline_win")
            require(r["outcome"] == expected, "invalid outcome")
            require(r["stop"] in (("phase_cap", "idle") if winner == -1 else ("victory",)), "invalid stop")
            for field in ("actions", "phases"):
                require(type(r[field]) is int and r[field] >= 0, "invalid " + field)
            for field in ("retreats", "attacks", "purchases", "spend", "urgent_relays", *RUNTIME):
                v = r[field]
                require(isinstance(v, list) and len(v) == 2 and all(type(n) is int and n >= 0 for n in v), "invalid " + field)
            require(isinstance(r["opening_trace"], list) and len(r["opening_trace"]) <= 4, "invalid opening trace")
            records[key] = r
    require(records.keys() == expected_keys(), "incomplete matrix")
    for key, row in records.items():
        peer = records[(*key[:-1], 1 - key[-1])]
        require(row["initial_sha256"] == peer["initial_sha256"], "policy swap changed initial state")
    return records


def compare(baseline, candidate):
    require(baseline.keys() == candidate.keys() == expected_keys(), "different match keys")
    differences = []
    for key in sorted(baseline):
        before, after = baseline[key], candidate[key]
        fields = sorted(k for k in FIELDS - RUNTIME if before[k] != after[k])
        if fields:
            differences.append(dict(key=key, fields=fields))
    require(not differences, "behavior changed: " + json.dumps(differences[:12]))
    return dict(matches=len(baseline), identical_behavior=len(baseline),
                outcomes=dict(Counter(r["outcome"] for r in candidate.values())))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline", nargs=2, metavar=("DIR", "SHA"), required=True)
    p.add_argument("--candidate", nargs=3, metavar=("LABEL", "DIR", "SHA"), action="append", required=True)
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    base = read_league(Path(a.baseline[0]), a.baseline[1])
    results = []
    labels = set()
    for label, path, commit in a.candidate:
        require(label not in labels, "duplicate candidate label")
        labels.add(label)
        report = compare(base, read_league(Path(path), commit))
        results.append(dict(label=label, commit=commit, **report))
    report = dict(baseline=a.baseline[1], comparisons=results, excluded_runtime_fields=sorted(RUNTIME))
    a.output.mkdir(parents=True, exist_ok=True)
    (a.output / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
    lines = ["## Full-match behavior parity", "", "Runtime timings are excluded; this is not an independent balance corpus.", "",
             "| Candidate | Exact matches | Adapted wins | Baseline wins | Censored |", "|---|---:|---:|---:|---:|"]
    for row in results:
        o = row["outcomes"]
        lines.append(f"| {row['label']} | {row['identical_behavior']}/{row['matches']} | {o.get('adapted_win',0)} | {o.get('baseline_win',0)} | {o.get('censored',0)} |")
    (a.output / "summary.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    print("PASS full-match parity: " + str(sum(r["matches"] for r in results)) + " exact matched comparisons")


if __name__ == "__main__":
    main()
