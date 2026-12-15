#!/usr/bin/env python3
"""Run and assess paired initiative experiments; standard library only."""
import argparse
import collections
import concurrent.futures
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = "tests/test_initiative_experiments.gd"
RECEIPT = "PASS paired initiative experiments"
CANDIDATES = ("baseline", "round_scoring", "opening_3", "elimination",
              "reply_100", "reply_200", "opening_1", "opening_2",
              "opening_3_round", "opening_3_reply_100", "opening_3_reply_200",
              "combined", "urgency_both", "urgency_first", "urgency_second")
MODERN_ONLY = ("modern_external_3", "modern_external_4", "modern_external_5", "modern_external_6",
               "modern_reply_3", "modern_reply_4", "modern_reply_5", "modern_live_urgency")
ALL_CANDIDATES = CANDIDATES + MODERN_ONLY
COHORTS = {"fixed": (0, 1, 2), "calibration": (104, 201, 306, 403),
           "holdout": (1104, 2201, 3306, 4403)}
RULESETS = ("classic", "modern")
FAILURE = re.compile(r"SCRIPT ERROR:|ERROR:|Assertion failed", re.I)
HASH = re.compile(r"[0-9a-f]{64}")

def scenarios(ruleset, cohort):
    return COHORTS[cohort] + ((3,) if ruleset == "modern" and cohort == "fixed" else ())

def key(row):
    return row["seed"] or row["map"], row["fog"], row["first"]

def expected(ruleset, cohort):
    return {(scenario, fog, first) for scenario in scenarios(ruleset, cohort)
            for fog in (False, True) for first in (0, 1)}

def validate(row):
    if row["candidate"] not in ALL_CANDIDATES or row["ruleset"] not in RULESETS or row["cohort"] not in COHORTS:
        raise ValueError("Unknown experiment")
    candidate = row["candidate"]
    if candidate in MODERN_ONLY and row["ruleset"] != "modern":
        raise ValueError("Tempo interventions are modern-only")
    if candidate in MODERN_ONLY:
        if type(row.get("reply_orders")) is not int or row["reply_orders"] < 0:
            raise ValueError("Missing responder orders")
        if candidate.startswith("modern_external_") and row["first_orders"] > int(candidate[-1]):
            raise ValueError("External first-phase cap exceeded")
        if candidate.startswith("modern_reply_") and (row["reply_orders"] > int(candidate[-1]) or row["first_orders"] > 3):
            raise ValueError("External reply cap exceeded")
    if type(row["fog"]) is not bool or type(row["first"]) is not int or row["first"] not in (0, 1):
        raise ValueError("Invalid pairing")
    if type(row["winner"]) is not int or row["winner"] not in (-1, 0, 1):
        raise ValueError("Invalid winner")
    if not re.fullmatch(r"[0-9a-f]{40}", row["source"]):
        raise ValueError("Invalid source SHA")
    if row["cohort"] == "fixed":
        if row["seed"] != 0:
            raise ValueError("Fixed scenario cannot have seed")
    elif row["seed"] <= 0 or row["map"] != row["seed"] % 4:
        raise ValueError("Invalid seed/template mapping")
    if key(row) not in expected(row["ruleset"], row["cohort"]):
        raise ValueError("Unexpected scenario")
    outcome = "censored" if row["winner"] == -1 else ("first_win" if row["winner"] == row["first"] else "second_win")
    if row["outcome"] != outcome:
        raise ValueError("Inconsistent winner")
    if row["stop"] not in (("idle", "phase_cap") if outcome == "censored" else ("relay", "elimination")):
        raise ValueError("Inconsistent termination")
    for name in ("initial_sha256", "final_sha256"):
        if not HASH.fullmatch(row[name]):
            raise ValueError("Invalid state hash")
    for name in ("turns", "purchases", "captured", "spent", "replayed", "restored", "decision_count", "decision_p95_us", "first_orders"):
        if type(row[name]) is not int or row[name] < 0:
            raise ValueError("Invalid metric: " + name)
    if sum(row["action_counts"].values()) != row["replayed"]:
        raise ValueError("Action count mismatch")
    if row["decision_count"] < row["replayed"]:
        raise ValueError("Decision count mismatch")
    return row

def parse_log(log, task, source):
    ruleset, cohort, candidate, scenario = task
    if FAILURE.search(log) or RECEIPT not in log.splitlines():
        raise ValueError("Missing clean PASS receipt")
    rows = [validate(json.loads(line[len("BALANCE_GAME "):])) for line in log.splitlines()
            if line.startswith("BALANCE_GAME ")]
    if len(rows) != 4 or {key(r) for r in rows} != {(scenario, f, i) for f in (False, True) for i in (0, 1)}:
        raise ValueError("Incomplete or duplicate shard")
    if any((r["ruleset"], r["cohort"], r["candidate"], r["source"]) !=
           (ruleset, cohort, candidate, source) for r in rows):
        raise ValueError("Shard identity mismatch")
    return rows

def summarize(rows):
    grouped = collections.defaultdict(dict)
    sources = {r["source"] for r in rows}
    if len(sources) != 1:
        raise ValueError("Exactly one source commit per report")
    for row in rows:
        validate(row)
        group = row["ruleset"], row["cohort"], row["candidate"]
        if key(row) in grouped[group]:
            raise ValueError("Duplicate game")
        grouped[group][key(row)] = row
    report = []
    for (ruleset, cohort, candidate), games in sorted(grouped.items()):
        if set(games) != expected(ruleset, cohort):
            raise ValueError("Incomplete group: " + str((ruleset, cohort, candidate)))
        baseline = grouped.get((ruleset, cohort, "baseline"))
        if baseline is None or set(baseline) != set(games):
            raise ValueError("Missing matched baseline")
        live = grouped.get((ruleset, cohort, "opening_3"))
        if live is None or set(live) != set(games):
            raise ValueError("Missing matched live-opening control")
        live_transitions = collections.Counter(
            live[k]["outcome"] + "->" + row["outcome"] for k, row in games.items())
        counts = collections.Counter(r["outcome"] for r in games.values())
        first, second, censored = (counts[x] for x in ("first_win", "second_win", "censored"))
        n = len(games)
        # Unfinished games are not draws or wins. Bounds account for all of them.
        bounds = [first/n, (first+censored)/n]
        transitions = collections.Counter(
            baseline[k]["outcome"] + "->" + row["outcome"] for k, row in games.items())
        # Pure policy changes must not change initial state. Modern round_scoring
        # is already the standard, so it is a no-op control.
        if candidate.startswith("urgency_") or (ruleset == "modern" and candidate == "round_scoring"):
            if any(row["initial_sha256"] != baseline[k]["initial_sha256"] for k, row in games.items()):
                raise ValueError("Policy changed initial state")
        if ruleset == "modern" and candidate == "round_scoring":
            if any(row["final_sha256"] != baseline[k]["final_sha256"] for k, row in games.items()):
                raise ValueError("Modern no-op changed result")
        if candidate.startswith("modern_external_"):
            if any(row["initial_sha256"] != baseline[k]["initial_sha256"] for k, row in games.items()):
                raise ValueError("External cap changed starting state")
        if candidate.startswith("modern_reply_") or candidate == "modern_live_urgency":
            if any(row["initial_sha256"] != live[k]["initial_sha256"] for k, row in games.items()):
                raise ValueError("Reply cap or policy changed starting state")
        if ruleset == "modern" and candidate == "opening_3_round":
            if any(row["initial_sha256"] != live[k]["initial_sha256"] or row["final_sha256"] != live[k]["final_sha256"] for k, row in games.items()):
                raise ValueError("Modern live-opening no-op changed state")
        # Compare responder minus starter at the first complete round,
        # never substitute a zero for a match ending before that snapshot.
        round_deltas = collections.defaultdict(list)
        for row in games.values():
            snapshot = row["first_round"]
            for metric in ("alive", "hp", "cities", "relays", "credits", "scores"):
                pair = snapshot.get(metric, [])
                if len(pair) == 2:
                    round_deltas[metric].append(pair[1-row["first"]] - pair[row["first"]])
        round_report = {metric: {"n": len(values), "mean_responder_minus_starter": sum(values)/len(values)}
                        for metric, values in round_deltas.items()}
        per_map = {}
        for scenario in scenarios(ruleset, cohort):
            per_map[str(scenario)] = dict(collections.Counter(
                r["outcome"] for k, r in games.items() if k[0] == scenario))
        report.append(dict(ruleset=ruleset, cohort=cohort, candidate=candidate,
                           games=n, first=first, second=second, censored=censored,
                           first_win_bounds=bounds, paired_transitions=dict(transitions),
                           live_opening_transitions=dict(live_transitions), first_round=round_report,
                           opening_orders={"first_mean":sum(r["first_orders"] for r in games.values())/n,
                                           "reply_mean":sum(r.get("reply_orders",0) for r in games.values())/n if all("reply_orders" in r for r in games.values()) else None},
                           per_map=per_map, termination=dict(collections.Counter(r["stop"] for r in games.values())),
                           purchases=sum(r["purchases"] for r in games.values()),
                           captures=sum(r["captured"] for r in games.values()),
                           replayed=sum(r["replayed"] for r in games.values()),
                           decision_p95_us_max=max(r["decision_p95_us"] for r in games.values())))
    return {"source": next(iter(sources)), "groups": report,
            "warning": "Deterministic paired fixtures are not independent human games. No automatic approval."}

def run_shard(task, args, source):
    ruleset, cohort, candidate, scenario = task
    folder = args.out / ruleset / cohort / candidate
    folder.mkdir(parents=True, exist_ok=True)
    log_path = folder / (str(scenario) + ".log")
    env = dict(os.environ, TARVOKA_QA_SOURCE=source,
               TARVOKA_BALANCE_RULESET=ruleset, TARVOKA_BALANCE_COHORT=cohort,
               TARVOKA_BALANCE_CANDIDATE=candidate, TARVOKA_BALANCE_SCENARIO=str(scenario))
    cmd = [sys.executable, str(ROOT / "tools/run_isolated_godot_qa.py"),
           "--godot", args.godot, "--timeout", str(args.timeout),
           "--require-receipt", SCRIPT, RECEIPT, SCRIPT]
    with log_path.open("x", encoding="utf-8") as log:
        proc = subprocess.run(cmd, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT, check=False)
    if proc.returncode:
        raise RuntimeError("Failed shard: " + str(log_path))
    rows = parse_log(log_path.read_text(encoding="utf-8"), task, source)
    log_path.with_suffix(".jsonl").write_text("".join(json.dumps(row, sort_keys=True)+"\n" for row in rows), encoding="utf-8")
    print("PASS", *task, flush=True)
    return rows

def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("run")
    run.add_argument("--godot", default="godot")
    run.add_argument("--ruleset", nargs="+", choices=RULESETS, default=["classic"])
    run.add_argument("--cohort", nargs="+", choices=COHORTS, default=["fixed"])
    run.add_argument("--candidate", nargs="+", choices=ALL_CANDIDATES, default=list(CANDIDATES))
    run.add_argument("--jobs", type=int, default=2)
    run.add_argument("--timeout", type=int, default=600)
    run.add_argument("--out", type=Path, required=True)
    analyze = sub.add_parser("analyze")
    analyze.add_argument("dirs", nargs="+", type=Path)
    analyze.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "run":
        if not 1 <= args.jobs <= 8 or not 1 <= args.timeout <= 600 or not {"baseline","opening_3"}.issubset(args.candidate):
            parser.error("Require baseline and opening_3, 1–8 jobs and 1–600s per script")
        if any(len(v) != len(set(v)) for v in (args.ruleset, args.cohort, args.candidate)):
            parser.error("Duplicate matrix selector")
        if any(c in MODERN_ONLY for c in args.candidate) and args.ruleset != ["modern"]:
            parser.error("External tempo candidates require --ruleset modern")
        source = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        if subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT, text=True).strip():
            parser.error("Refusing dirty tracked files: source SHA must describe tested code")
        args.out = args.out.resolve()
        args.out.mkdir(parents=True, exist_ok=False)
        tasks = [(r, c, v, m) for r in args.ruleset for c in args.cohort
                 for v in args.candidate for m in scenarios(r, c)]
        rows = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
            futures = [pool.submit(run_shard, task, args, source) for task in tasks]
            for future in concurrent.futures.as_completed(futures):
                rows.extend(future.result())
        output = args.out / "summary.json"
    else:
        rows = [json.loads(line) for directory in args.dirs for path in sorted(directory.rglob("*.jsonl"))
                for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
        output = args.output
    with output.open("x", encoding="utf-8") as handle:
        json.dump(summarize(rows), handle, indent=2, sort_keys=True)
        handle.write("\n")
    print("Report:", output)

if __name__ == "__main__":
    main()
