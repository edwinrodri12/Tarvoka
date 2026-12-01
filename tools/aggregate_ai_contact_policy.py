#!/usr/bin/env python3
"""Audit matched tactical policy evidence. Modes are separate, not pooled."""
import argparse
from collections import Counter
import json
from pathlib import Path

POLICIES = ("focus", "capture")
FIXTURES = {
    "compact_new": (92841, "10x8", "clear"),
    "medium_new": (92842, "24x18", "rain"),
    "large_new": (92843, "40x30", "snow"),
}
VECTORS = ("attacks", "retreats", "purchases", "spend", "cpu_us", "max_step_us",
           "focus_orders", "kills", "damage", "city_captures", "producer_captures")
METRICS = ("attacks", "purchases", "spend", "kills", "damage", "city_captures",
           "producer_captures", "focus_orders")
FIELDS = set(VECTORS) | {"policy", "fixture", "map", "dims", "seed", "weather",
    "fog", "first", "adapted_side", "initial_sha256", "final_sha256",
    "winner", "outcome", "stop", "phases", "actions", "opening_trace"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(value, length):
    return isinstance(value, str) and len(value) == length and all(c in "0123456789abcdef" for c in value)


def read_mode(root, commit, mode):
    require(mode in ("relay", "no_relay") and digest(commit, 40), "invalid source")
    prefix = "contact-policy-" if mode == "relay" else "contact-no-relay-"
    expected = {prefix + policy + "-" + fixture for policy in POLICIES for fixture in FIXTURES}
    require({p.name for p in root.iterdir() if p.is_dir() and p.name.startswith(prefix)} == expected, "incomplete artifacts")
    extra = ("capture_redirects", "urban_orders") if mode == "no_relay" else ()
    rows = {}
    for policy in POLICIES:
        for fixture, (seed, dims, weather) in FIXTURES.items():
            folder = root / (prefix + policy + "-" + fixture)
            require((folder / "commit.txt").read_text().strip() == commit, "source commit mismatch")
            data = [json.loads(line) for line in (folder / "games.jsonl").read_text().splitlines() if line.strip()]
            require(len(data) == 8, "wrong cell size")
            for r in data:
                require(set(r) == FIELDS | set(extra), "wrong record schema")
                require(r["policy"] == policy and r["fixture"] == fixture and r["seed"] == seed
                        and r["dims"] == dims and r["weather"] == weather and r["map"] == 0, "fixture mismatch")
                require(type(r["fog"]) is bool and type(r["first"]) is int and r["first"] in (0, 1)
                        and type(r["adapted_side"]) is int and r["adapted_side"] in (0, 1), "invalid matchup")
                key = (policy, fixture, r["fog"], r["first"], r["adapted_side"])
                require(key not in rows, "duplicate match")
                require(all(digest(r[f], 64) for f in ("initial_sha256", "final_sha256")), "bad digest")
                winner = r["winner"]
                require(type(winner) is int and winner in (-1, 0, 1), "bad winner")
                outcome = "censored" if winner == -1 else ("adapted_win" if winner == r["adapted_side"] else "baseline_win")
                require(r["outcome"] == outcome, "winner/outcome conflict")
                require(r["stop"] in (("phase_cap", "idle") if winner == -1 else ("victory",)), "invalid stop")
                require(type(r["phases"]) is int and 1 <= r["phases"] <= 24, "invalid phase bound")
                require(type(r["actions"]) is int and r["actions"] >= 0, "invalid action count")
                for field in (*VECTORS, *extra):
                    v = r[field]
                    require(isinstance(v, list) and len(v) == 2 and all(type(n) is int and n >= 0 for n in v), "bad " + field)
                a, b = r["adapted_side"], 1-r["adapted_side"]
                require(r["focus_orders"][b] == 0 and (policy == "focus" or r["focus_orders"][a] == 0), "focus leakage")
                require(all(r["focus_orders"][i] <= r["attacks"][i] for i in (0,1)), "focus exceeds attacks")
                if extra:
                    require(r["capture_redirects"][b] == 0 and (policy == "capture" or r["capture_redirects"][a] == 0), "capture leakage")
                    require(all(r["capture_redirects"][i] <= r["urban_orders"][i] for i in (0,1)), "redirect exceeds urban orders")
                trace = r["opening_trace"]
                require(isinstance(trace, list) and len(trace) <= 4, "invalid trace")
                for i, phase in enumerate(trace):
                    require(phase["phase"] == i+1 and phase["side"] == (r["first"]+i)%2, "opening trace identity")
                    require(type(phase["orders"]) is int and phase["orders"] >= 0, "bad opening orders")
                    require(i != 0 or phase["orders"] <= 3, "opening budget exceeded")
                    require(("scores" in phase) == (mode == "relay"), "wrong victory mode")
                rows[key] = r
    require(len(rows) == 48, "incomplete matrix")
    for key, row in rows.items():
        policy, fixture, fog, first, a = key
        other = "capture" if policy == "focus" else "focus"
        for peer in ((policy, fixture, fog, first, 1-a),(other, fixture, fog, first, a)):
            require(peer in rows and rows[peer]["initial_sha256"] == row["initial_sha256"], "initial-state mismatch")
    return rows


def summarize(rows, mode):
    metrics = (*METRICS, "capture_redirects", "urban_orders") if mode == "no_relay" else METRICS
    summaries = []
    for policy in POLICIES:
        for fixture in ("all", *FIXTURES):
            for fog in (None, False, True):
                group = [r for k,r in rows.items() if k[0] == policy and fixture in ("all",k[1]) and (fog is None or fog == k[2])]
                sums = {field:[sum(r[field][r["adapted_side"]] for r in group),
                               sum(r[field][1-r["adapted_side"]] for r in group)] for field in metrics}
                outcomes = Counter(dict.fromkeys(("adapted_win","baseline_win","censored"),0))
                outcomes.update(r["outcome"] for r in group)
                summaries.append(dict(policy=policy,fixture=fixture,fog=fog,games=len(group),outcomes=dict(outcomes),metrics=sums))
    cross = sum(r["final_sha256"] == rows[("capture",*k[1:])]["final_sha256"] for k,r in rows.items() if k[0] == "focus")
    return dict(mode=mode,records=len(rows),cross_policy_equal_final=cross,summary=summaries)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--mode", choices=("relay","no_relay"), required=True)
    p.add_argument("--root", type=Path, required=True)
    p.add_argument("--commit", required=True)
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    report = summarize(read_mode(a.root,a.commit,a.mode),a.mode)
    report["commit"] = a.commit
    a.output.mkdir(parents=True,exist_ok=True)
    (a.output/"summary.json").write_text(json.dumps(report,indent=2)+"\n")
    lines = ["## Contact policy evidence: "+a.mode,"","Modes must not be pooled. Censored matches are not wins.",
             "Capture redirects are only measured in no-relay mode.","",
             "| Policy | Wins | Losses | Censored | Focus orders | Captures (candidate/baseline) |",
             "|---|---:|---:|---:|---:|---:|"]
    for row in report["summary"]:
        if row["fixture"] != "all" or row["fog"] is not None:
            continue
        o,m = row["outcomes"],row["metrics"]
        lines.append(f"| {row['policy']} | {o['adapted_win']} | {o['baseline_win']} | {o['censored']} | {m['focus_orders'][0]} | {m['city_captures'][0]}/{m['city_captures'][1]} |")
    lines.append(f"\nEqual final digests across policy variants: {report['cross_policy_equal_final']}/24.")
    (a.output/"summary.md").write_text("\n".join(lines)+"\n")
    print("\n".join(lines))
    print(f"PASS contact evidence audit: {report['records']} {a.mode} records")


if __name__ == "__main__":
    main()
