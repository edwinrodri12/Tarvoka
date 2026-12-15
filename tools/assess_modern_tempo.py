#!/usr/bin/env python3
"""Audit both predeclared modern tempo cohorts; never promote native rules."""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import zipfile

import run_initiative_experiments as lab

SOURCE = "3639637b03cbc19c0d8b8c495879d3f6abd34a47"
COHORTS = ("fixed", "calibration")
ARMS = ("baseline", "opening_3") + lab.MODERN_ONLY
ELIGIBLE = tuple(a for a in lab.MODERN_ONLY if a not in ("modern_external_3", "modern_live_urgency"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_zip(path, cohort):
    """Validate the raw Godot receipt and compare every derived JSONL row."""
    expected = {f"modern/{cohort}/{a}/{s}" for a in ARMS for s in lab.scenarios("modern", cohort)}
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "Duplicate ZIP member")
        for suffix in (".log", ".jsonl"):
            actual = {n[:-len(suffix)] for n in names if n.endswith(suffix)}
            require(actual == expected, "Incomplete or extraneous shard files")
        rows = []
        for stem in sorted(expected):
            _, _, arm, scenario = stem.split("/")
            parsed = lab.parse_log(z.read(stem + ".log").decode("utf-8"),
                                   ("modern", cohort, arm, int(scenario)), SOURCE)
            records = [json.loads(line) for line in z.read(stem + ".jsonl").splitlines() if line.strip()]
            require(sorted(parsed, key=lab.key) == sorted(records, key=lab.key), "Log/JSONL mismatch")
            rows.extend(parsed)
    return rows


def counts(rows):
    c = Counter(r["outcome"] for r in rows)
    n = len(rows)
    require(n > 0, "Empty stratum")
    a, b, u = (c[k] for k in ("first_win", "second_win", "censored"))
    return dict(n=n, first=a, second=b, censored=u,
                risk=max(abs(a/n-.5), abs((a+u)/n-.5)))


def profile(rows):
    pairs = defaultdict(dict)
    for r in rows:
        pairs[(r["cohort"], lab.key(r)[0], r["fog"])][r["first"]] = r["winner"]
    patterns = Counter()
    for p in pairs.values():
        require(set(p) == {0, 1}, "Missing reversed initiative")
        a, b = p[0], p[1]
        patterns["unresolved" if -1 in (a,b) else "fixed_side" if a == b else "starter" if a == 0 else "responder"] += 1
    return dict(overall=counts(rows),
                by_cohort={c:counts([r for r in rows if r["cohort"] == c]) for c in sorted({r["cohort"] for r in rows})},
                by_fog={str(f).lower():counts([r for r in rows if r["fog"] == f]) for f in (False,True)},
                by_template={str(t):counts([r for r in rows if r["map"] == t]) for t in range(4)},
                pair_patterns=dict(patterns),
                first_orders_mean=sum(r["first_orders"] for r in rows)/len(rows),
                reply_orders_mean=sum(r["reply_orders"] for r in rows)/len(rows))


def checks(p, control):
    return dict(improves_parity=p["overall"]["risk"] < control["overall"]["risk"],
                no_more_censored=p["overall"]["censored"] <= control["overall"]["censored"],
                no_worse_cohort=all(v["risk"] <= control["by_cohort"][k]["risk"] for k,v in p["by_cohort"].items()),
                no_worse_fog=all(v["risk"] <= control["by_fog"][k]["risk"] for k,v in p["by_fog"].items()),
                no_worse_worst_template=max(v["risk"] for v in p["by_template"].values()) <= max(v["risk"] for v in control["by_template"].values()),
                no_more_fixed_side=p["pair_patterns"].get("fixed_side",0) <= control["pair_patterns"].get("fixed_side",0))


def assess(rows, fixed_only=False):
    cohorts = COHORTS[:1] if fixed_only else COHORTS
    expected = {(c,a,k) for c in cohorts for a in ARMS for k in lab.expected("modern", c)}
    require(len(rows) == len(expected), "Incomplete or extraneous matrix")
    require(all(r["source"] == SOURCE and r["ruleset"] == "modern" for r in rows), "Wrong simulation source or ruleset")
    require({(r["cohort"],r["candidate"],lab.key(r)) for r in rows} == expected, "Wrong cohort or arm")
    require(all(type(r.get("reply_orders")) is int and r["reply_orders"] >= 0 for r in rows), "Missing responder telemetry")
    summary = lab.summarize(rows)
    profiles = {a:profile([r for r in rows if r["candidate"] == a]) for a in ARMS}
    live = {(r["cohort"],lab.key(r)):r for r in rows if r["candidate"] == "opening_3"}
    external = [r for r in rows if r["candidate"] == "modern_external_3"]
    parity = dict(games=len(external), final_hash_matches=sum(r["final_sha256"] == live[(r["cohort"],lab.key(r))]["final_sha256"] for r in external))
    # Fixed-only output must never select a candidate. Both cohorts are required.
    results = {} if fixed_only else {a:checks(profiles[a],profiles["opening_3"]) for a in ELIGIBLE}
    shortlist = [a for a in ELIGIBLE if a in results and all(results[a].values())]
    stable = [{k:v for k,v in r.items() if k != "decision_p95_us"} for r in rows]
    stable.sort(key=lambda r:(r["cohort"],r["candidate"],lab.key(r)))
    digest = hashlib.sha256(json.dumps(stable,sort_keys=True,separators=(",",":")).encode()).hexdigest()
    return dict(source=SOURCE, complete=not fixed_only, rows=len(rows), training_sha256=digest,
                replayed=sum(g["replayed"] for g in summary["groups"]), profiles=profiles,
                native_external_three=parity, checks=results, shortlist=shortlist,
                warning="External caps are QA controls only. No native implementation or release approval. Never use the old holdout for these candidates.")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--fixed", type=Path, required=True)
    p.add_argument("--calibration", type=Path)
    p.add_argument("--fixed-only", action="store_true")
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    if a.fixed_only == bool(a.calibration):
        p.error("Provide calibration or explicitly request fixed-only diagnostics")
    rows = read_zip(a.fixed,"fixed")
    if a.calibration:
        rows += read_zip(a.calibration,"calibration")
    result = assess(rows,a.fixed_only)
    with a.output.open("x",encoding="utf-8") as f:
        json.dump(result,f,indent=2,sort_keys=True)
        f.write("\n")
    print("Verified",result["rows"],"games; complete:",result["complete"],"shortlist:",result["shortlist"])


if __name__ == "__main__":
    main()
