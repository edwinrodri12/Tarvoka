#!/usr/bin/env python3
"""Freeze a shortlist before holdout; never auto-promote gameplay changes."""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import zipfile

import run_initiative_experiments as lab

# A symmetric policy may be considered only if compared against the
# actual 3-order live opening. Asymmetric urgency arms and no-relay arms
# are diagnostic, not candidates for a universal competitive ruleset.
ELIGIBLE = ("opening_3", "opening_3_round", "opening_3_reply_100",
            "opening_3_reply_200", "opening_1", "opening_2", "combined")
TRAINING = ("fixed", "calibration")
REQUIRED = ("baseline",) + ELIGIBLE

def load_rows(paths):
    for path in paths:
        if path.is_dir():
            for p in sorted(path.rglob("*.jsonl")):
                yield from (json.loads(line) for line in p.read_text(encoding="utf-8").splitlines() if line.strip())
        elif path.suffix == ".zip":
            with zipfile.ZipFile(path) as z:
                for name in sorted(z.namelist()):
                    if name.endswith(".jsonl"):
                        yield from (json.loads(line) for line in z.read(name).decode("utf-8").splitlines() if line.strip())
        else:
            raise ValueError("Expected an evidence directory or ZIP: " + str(path))

def counts(rows):
    c = collections.Counter(r["outcome"] for r in rows)
    n = len(rows)
    if not n:
        raise ValueError("Empty stratum")
    a,b,u = (c[k] for k in ("first_win","second_win","censored"))
    # Worst possible deviation if every unresolved game eventually
    # favors either side. Unfinished games never improve the score.
    risk = max(abs(a/n-.5), abs((a+u)/n-.5))
    return dict(n=n, first=a, second=b, censored=u, risk=risk)

def profile(rows):
    overall = counts(rows)
    by_cohort = {c:counts([r for r in rows if r["cohort"]==c]) for c in sorted({r["cohort"] for r in rows})}
    by_fog = {str(f).lower():counts([r for r in rows if r["fog"]==f]) for f in (False,True)}
    by_template = {str(m):counts([r for r in rows if r["map"]==m]) for m in sorted({r["map"] for r in rows})}
    pairs = collections.defaultdict(dict)
    for r in rows:
        pairs[(r["cohort"],lab.key(r)[0],r["fog"])][r["first"]]=r["winner"]
    patterns = collections.Counter()
    for pair in pairs.values():
        if set(pair)!={0,1}:
            raise ValueError("Missing initiative reversal")
        a,b=pair[0],pair[1]
        patterns["unresolved" if -1 in (a,b) else "fixed_side" if a==b else "starter" if a==0 else "responder"] += 1
    return dict(overall=overall, by_cohort=by_cohort, by_fog=by_fog, by_template=by_template,
                pair_patterns=dict(patterns),
                max_game_p95_us=max(r["decision_p95_us"] for r in rows),
                mean_game_p95_us=sum(r["decision_p95_us"] for r in rows)/len(rows))

def rank(profile):
    # No p-values: fixtures are deterministic and correlated. Prefer
    # completing games, then overall initiative parity, then robust strata.
    a=profile["overall"]
    return (a["censored"],a["risk"],max(v["risk"] for v in profile["by_cohort"].values()),
            max(v["risk"] for v in profile["by_fog"].values()),
            max(v["risk"] for v in profile["by_template"].values()),
            profile["pair_patterns"].get("fixed_side",0))

def grouped(rows, cohorts, required):
    lab.summarize(rows)  # enforces SHA, receipts schema, completeness and paired hashes
    by=collections.defaultdict(list)
    for r in rows:
        if r["cohort"] not in cohorts:
            raise ValueError("Unexpected cohort (possible holdout leakage)")
        by[(r["ruleset"],r["candidate"])].append(r)
    for mode in lab.RULESETS:
        for candidate in required[mode]:
            values=by.get((mode,candidate),[])
            if set(r["cohort"] for r in values)!=set(cohorts):
                raise ValueError("Incomplete selection data: "+str((mode,candidate)))
    return by

def fingerprint(rows):
    # Exclude machine timing, include every outcome and exact state hash.
    stable=[{k:v for k,v in r.items() if k!="decision_p95_us"} for r in rows]
    stable.sort(key=lambda r:(r["ruleset"],r["cohort"],r["candidate"],lab.key(r)))
    return hashlib.sha256(json.dumps(stable,sort_keys=True,separators=(",",":")).encode()).hexdigest()

def select(rows):
    # The evidence plan promised ALL fifteen arms, including diagnostics.
    # Do not accept selective omission of arms from a completed cohort.
    by=grouped(rows,TRAINING,{r:lab.CANDIDATES for r in lab.RULESETS})
    expected_total=sum(len(lab.expected(mode,cohort))*len(lab.CANDIDATES)
                       for mode in lab.RULESETS for cohort in TRAINING)
    if len(rows)!=expected_total:
        raise ValueError("Incomplete or extraneous training matrix")
    modes={}
    for mode in lab.RULESETS:
        profiles={c:profile(by[(mode,c)]) for c in REQUIRED}
        control=profiles["opening_3"]
        shortlist=[]
        for candidate in sorted(ELIGIBLE,key=lambda c:(rank(profiles[c]),c)):
            p=profiles[candidate]
            if candidate=="opening_3":
                continue
            # Must improve overall parity and not increase censoring.
            # Reject increased bias in either training cohort or fog mode.
            # Equal-score candidates need not be tested merely to find a winner.
            if (p["overall"]["censored"]<=control["overall"]["censored"]
                and p["overall"]["risk"]<control["overall"]["risk"]
                and all(v["risk"]<=control["by_cohort"][k]["risk"] for k,v in p["by_cohort"].items())
                and all(v["risk"]<=control["by_fog"][k]["risk"] for k,v in p["by_fog"].items())
                and max(v["risk"] for v in p["by_template"].values())<=max(v["risk"] for v in control["by_template"].values())
                and p["pair_patterns"].get("fixed_side",0)<=control["pair_patterns"].get("fixed_side",0)):
                shortlist.append(candidate)
        modes[mode]={"shortlist":shortlist[:2],"profiles":profiles,
                     "holdout_candidates":["baseline","opening_3"]+shortlist[:2]}
    return {"schema":1,"source":rows[0]["source"],"training_sha256":fingerprint(rows),"modes":modes,
            "warning":"Research shortlist only. No automatic promotion; small correlated fixtures do not establish human balance."}

def assess_holdout(rows, plan):
    if plan.get("schema")!=1 or not all(r["source"]==plan["source"] for r in rows):
        raise ValueError("Holdout must use exact frozen simulation commit")
    required={}
    for mode in lab.RULESETS:
        entry=plan["modes"][mode]
        shortlist=entry["shortlist"]
        if (not isinstance(shortlist,list) or len(shortlist)>2 or len(set(shortlist))!=len(shortlist)
            or any(c not in ELIGIBLE or c=="opening_3" for c in shortlist)
            or entry["holdout_candidates"]!=["baseline","opening_3"]+shortlist):
            raise ValueError("Invalid frozen shortlist")
        required[mode]=entry["holdout_candidates"]
    by=grouped(rows,("holdout",),required)
    if set(by)!={(mode,c) for mode in lab.RULESETS for c in required[mode]}:
        raise ValueError("Holdout contains unplanned candidates")
    report={}
    for mode in lab.RULESETS:
        profiles={c:profile(by[(mode,c)]) for c in required[mode]}
        control=profiles["opening_3"]
        checks={}
        for c in plan["modes"][mode]["shortlist"]:
            p=profiles[c]
            checks[c]=dict(improves_parity=p["overall"]["risk"]<control["overall"]["risk"],
                           no_more_censored=p["overall"]["censored"]<=control["overall"]["censored"],
                           no_worse_fog=all(v["risk"]<=control["by_fog"][k]["risk"] for k,v in p["by_fog"].items()),
                           no_worse_worst_template=max(v["risk"] for v in p["by_template"].values())<=max(v["risk"] for v in control["by_template"].values()),
                           no_more_fixed_side=p["pair_patterns"].get("fixed_side",0)<=control["pair_patterns"].get("fixed_side",0))
        report[mode]={"profiles":profiles,"candidate_checks":checks}
    return {"source":plan["source"],"training_sha256":plan["training_sha256"],
            "holdout_sha256":fingerprint(rows),"modes":report,
            "warning":"Not a release gate by itself. Review maps, performance, strategy diversity and human play."}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("phase",choices=("select","holdout"))
    p.add_argument("inputs",nargs="+",type=Path)
    p.add_argument("--plan",type=Path)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    rows=list(load_rows(a.inputs))
    if a.phase=="holdout" and not a.plan:
        p.error("holdout requires a frozen --plan")
    report=select(rows) if a.phase=="select" else assess_holdout(rows,json.loads(a.plan.read_text(encoding="utf-8")))
    with a.output.open("x",encoding="utf-8") as f:
        json.dump(report,f,indent=2,sort_keys=True)
        f.write("\n")
    if a.phase=="select":
        for mode, entry in report["modes"].items():
            print(mode, "holdout candidates:", " ".join(entry["holdout_candidates"]))
    print("Report:",a.output)

if __name__=="__main__":
    main()
