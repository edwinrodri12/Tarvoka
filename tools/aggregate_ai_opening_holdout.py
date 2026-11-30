#!/usr/bin/env python3
"""Audit actual, matched opening-cap results; no inference for missing games."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path

CAPS = ("3", "4")
WEATHERS = ("clear", "rain", "snow", "rain")
SIZES = {"compact": "10x8", "medium": "24x18", "large": "40x30"}
OUTCOMES = ("starter", "responder", "censored")
CORE_PATH = "scripts/core/OpeningBalance.gd"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def is_hash(value):
    return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def variant_bytes(original, cap):
    require(cap in CAPS, "unknown cap")
    value = cap
    result = original
    for name in ("MAX_FIRST_ORDERS", "MAX_VALID_LIMIT"):
        anchor = f"const {name} := 3\n".encode()
        require(original.count(anchor) == 1, f"unexpected source: {name}")
        result = result.replace(anchor, f"const {name} := {value}\n".encode())
    return result


def read_games(root, commit, original):
    expected_folders = {f"ai-opening-holdout-{c}-{s}" for c in CAPS for s in SIZES}
    require({p.name for p in root.iterdir() if p.is_dir() and p.name.startswith("ai-opening-holdout-")}
            == expected_folders, "missing/extra artifacts")
    records, terrain = {}, {}
    for cap in CAPS:
        expected_sha = sha(variant_bytes(original, cap))
        for size, dims in SIZES.items():
            folder = root / f"ai-opening-holdout-{cap}-{size}"
            require((folder/"commit.txt").read_text().strip() == commit, "wrong source commit")
            require((folder/"variant.sha256").read_text().split() == [expected_sha, CORE_PATH],
                    f"unexpected executed rules digest: {cap}/{size}")
            patch = (folder/"variant.patch").read_text()
            if cap == "3":
                require(not patch.strip(), "baseline rules were changed")
            else:
                additions = [x for x in patch.splitlines() if x.startswith("+") and not x.startswith("+++")]
                deletions = [x for x in patch.splitlines() if x.startswith("-") and not x.startswith("---")]
                names = ("MAX_FIRST_ORDERS","MAX_VALID_LIMIT")
                require(additions == [f"+const {n} := {cap}" for n in names]
                        and deletions == [f"-const {n} := 3" for n in names], "unexpected patch")
            rows = [json.loads(x) for x in (folder/"games.jsonl").read_text().splitlines() if x.strip()]
            require(len(rows) == 16, f"wrong row count: {cap}/{size}")
            for row in rows:
                require(row["cap"] == cap and row["fixture"] == size and row["dims"] == dims
                        and row["map"] == 0, "wrong fixture")
                require(type(row["template"]) is int and row["template"] in range(4)
                        and type(row["seed"]) is int and row["seed"] == 81140+row["template"]
                        and type(row["first"]) is int and row["first"] in (0,1)
                        and type(row["fog"]) is bool, "wrong seed/faction/fog")
                require(row["weather"] == WEATHERS[row["template"]], "wrong weather")
                key = (cap,size,row["template"],row["fog"],row["first"])
                require(key not in records, f"duplicate game: {key}")
                require(all(is_hash(row[k]) for k in ("terrain_sha256","initial_sha256","final_sha256")), "invalid digest")
                tk = (size,row["template"])
                require(terrain.setdefault(tk,row["terrain_sha256"]) == row["terrain_sha256"], "map changed between variants")
                winner = row["winner"]
                require(type(winner) is int and winner in (-1,0,1), "invalid winner")
                outcome = "censored" if winner == -1 else ("starter" if winner == row["first"] else "responder")
                expected_outcome = "censored" if winner == -1 else ("adapted_win" if winner == 0 else "baseline_win")
                require(row["initiative_outcome"] == outcome and row["outcome"] == expected_outcome
                        and row["adapted_side"] == 0, "wrong outcome")
                require(row["stop"] in (("phase_cap","idle") if winner == -1 else ("victory",)), "wrong stop")
                require(row["urgent_relays"] == [0,0], "unexpected policy")
                trace = row["opening_trace"]
                require(isinstance(trace,list) and 1 <= len(trace) <= 4, "missing opening trace")
                for i, phase in enumerate(trace):
                    require(phase["phase"] == i+1 and phase["side"] == (row["first"]+i)%2
                            and type(phase["orders"]) is int and phase["orders"] >= 0, "invalid opening trace")
                require(trace[0]["orders"] <= int(cap), "opening limit violated")
                records[key] = row
    require(len(records) == 96 and len(terrain) == 12, "incomplete matrix")
    return records


def summarize(records, commit):
    cells, transitions, strata = [], [], []
    for cap in CAPS:
        for size in (*SIZES, "all"):
            subset = [r for k,r in records.items() if k[0] == cap and size in (k[1],"all")]
            counts = Counter(dict.fromkeys(OUTCOMES,0))
            counts.update(r["initiative_outcome"] for r in subset)
            decided = counts["starter"] + counts["responder"]
            cells.append(dict(cap=cap,size=size,games=len(subset),wins=dict(counts),
                              absolute_gap=abs(counts["starter"]-counts["responder"]),
                              starter_share_decided=counts["starter"]/decided if decided else None))
        for size in SIZES:
            for template in range(4):
                for fog in (False,True):
                    a,b = (records[cap,size,template,fog,f] for f in (0,1))
                    outcomes = [r["initiative_outcome"] for r in (a,b)]
                    category = "censored" if "censored" in outcomes else (
                        outcomes[0] if outcomes[0] == outcomes[1] else "fixed_faction")
                    strata.append(dict(cap=cap,size=size,template=template,fog=fog,pair=category))
        if cap != "3":
            for size in (*SIZES,"all"):
                changes = Counter(dict.fromkeys(("same","starter_to_responder","responder_to_starter","censored"),0))
                for k,r in records.items():
                    if k[0] != cap or size not in (k[1],"all"):
                        continue
                    before = records[("3",*k[1:])]["initiative_outcome"]
                    after = r["initiative_outcome"]
                    transition = "censored" if "censored" in (before,after) else ("same" if before == after else before+"_to_"+after)
                    changes[transition] += 1
                transitions.append(dict(cap=cap,size=size,matched=dict(changes)))
    by_fog = []
    for cap in CAPS:
        for size in (*SIZES,"all"):
            for fog in (False,True):
                subset = [r for k,r in records.items() if k[0] == cap and size in (k[1],"all") and r["fog"] == fog]
                counts = Counter(dict.fromkeys(OUTCOMES,0))
                counts.update(r["initiative_outcome"] for r in subset)
                by_fog.append(dict(cap=cap,size=size,fog=fog,games=len(subset),wins=dict(counts)))
    return dict(commit=commit,records=96,map_configurations=12,cells=cells,matched_vs_cap3=transitions,mirrored_pairs=strata,by_fog=by_fog)


def markdown(report):
    lines = ["## Independent opening-cap holdout","",f"Source: `{report['commit']}`","",
             "96 validated games, 12 map configurations. Censored games are not wins.","",
             "| Cap | Size | Starter | Responder | Censored | Absolute gap |","|---|---|---:|---:|---:|---:|"]
    for cell in report["cells"]:
        w = cell["wins"]
        lines.append(f"| {cell['cap']} | {cell['size']} | {w['starter']} | {w['responder']} | {w['censored']} | {cell['absolute_gap']} |")
    lines.extend(["","| Cap vs 3 | Size | Starter → responder | Responder → starter | Unchanged | Censored |",
                  "|---|---|---:|---:|---:|---:|"])
    for row in report["matched_vs_cap3"]:
        w = row["matched"]
        lines.append(f"| {row['cap']} | {row['size']} | {w['starter_to_responder']} | {w['responder_to_starter']} | {w['same']} | {w['censored']} |")
    lines.extend(["","Holdout uses newer AI and distinct seeds/weather. Do not pool with historical sweep. Human playability review remains required. No shipped rule change.", ""])
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("artifacts",type=Path)
    p.add_argument("--commit",required=True)
    p.add_argument("--original",type=Path,default=Path(CORE_PATH))
    p.add_argument("--output",type=Path,required=True)
    a = p.parse_args()
    report = summarize(read_games(a.artifacts,a.commit,a.original.read_bytes()),a.commit)
    a.output.mkdir(parents=True,exist_ok=True)
    (a.output/"summary.json").write_text(json.dumps(report,indent=2)+"\n")
    (a.output/"summary.md").write_text(markdown(report))
    print(markdown(report))


if __name__ == "__main__":
    main()
