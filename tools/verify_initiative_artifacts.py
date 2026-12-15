#!/usr/bin/env python3
"""Verify original logs, JSONL, summaries and frozen selection evidence."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

import run_initiative_experiments as lab
import select_initiative_candidates as selector

SOURCE = "95f63514c8f513e30c6f2f42295687383956f124"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def verify_zip(path, allowed):
    """Read exactly one complete ruleset/cohort artifact; never extract it."""
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "Duplicate ZIP member")
        files = [n for n in names if not n.endswith("/")]
        jsonl = [n for n in files if n.endswith(".jsonl")]
        require(bool(jsonl), "No game records")
        prefixes = {tuple(n.split("/")[:2]) for n in jsonl}
        require(len(prefixes) == 1, "Mixed archive cohorts")
        mode, cohort = next(iter(prefixes))
        key = (mode, cohort)
        require(key in allowed, "Unexpected archive cohort")
        stems = {f"{mode}/{cohort}/{a}/{s}" for a in allowed[key]
                 for s in lab.scenarios(mode,cohort)}
        expected = {stem+suffix for stem in stems for suffix in (".log",".jsonl")}
        require(set(files) == expected | {"summary.json"}, "Missing or unexpected archive file")
        rows = []
        for stem in sorted(stems):
            _, _, arm, scenario = stem.split("/")
            raw = lab.parse_log(z.read(stem+".log").decode("utf-8"),
                                (mode,cohort,arm,int(scenario)),SOURCE)
            stored = [json.loads(l) for l in z.read(stem+".jsonl").splitlines() if l.strip()]
            require(sorted(raw,key=lab.key) == sorted(stored,key=lab.key), "Log/JSONL mismatch: "+stem)
            rows.extend(raw)
        report = lab.summarize(rows)
        require(report == json.loads(z.read("summary.json")), "Summary mismatch")
    return key, rows, len(stems)


def audit(paths, plan, phase):
    require(plan.get("schema") == 1 and plan.get("source") == SOURCE, "Wrong frozen plan source")
    if phase == "training":
        allowed = {(m,c):lab.CANDIDATES for m in lab.RULESETS for c in selector.TRAINING}
    elif phase == "holdout":
        allowed = {(m,"holdout"):plan["modes"][m]["holdout_candidates"] for m in lab.RULESETS}
    else:
        raise ValueError("Unknown phase")
    rows = []
    seen = set()
    evidence = []
    for path in paths:
        key, records, shards = verify_zip(path,allowed)
        require(key not in seen,"Duplicate archive cohort")
        seen.add(key)
        rows.extend(records)
        evidence.append(dict(ruleset=key[0],cohort=key[1],shards=shards,games=len(records),
                             zip_sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    require(seen == set(allowed), "Missing archive cohort")
    if phase == "training":
        report = selector.select(rows)
        require(report["training_sha256"] == plan["training_sha256"], "Frozen training fingerprint changed")
        for m in lab.RULESETS:
            for field in ("shortlist","holdout_candidates"):
                require(report["modes"][m][field] == plan["modes"][m][field], "Frozen selection changed")
    else:
        report = selector.assess_holdout(rows,plan)
    return dict(phase=phase,source=SOURCE,rows=len(rows),shards=sum(e["shards"] for e in evidence),
                replayed=sum(r["replayed"] for r in rows),archives=sorted(evidence,key=lambda e:(e["ruleset"],e["cohort"])),
                assessment=report)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("phase", choices=("training","holdout"))
    p.add_argument("archives", nargs="+", type=Path)
    p.add_argument("--plan", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    a = p.parse_args()
    report = audit(a.archives,json.loads(a.plan.read_text(encoding="utf-8")),a.phase)
    with a.output.open("x",encoding="utf-8") as f:
        json.dump(report,f,indent=2,sort_keys=True)
        f.write("\n")
    print("Verified",report["rows"],"games,",report["shards"],"shards and",report["replayed"],"orders")


if __name__ == "__main__":
    main()
