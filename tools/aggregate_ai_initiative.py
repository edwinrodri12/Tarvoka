#!/usr/bin/env python3
"""Validate the complete initiative experiment; never infer missing outcomes."""
import argparse
from collections import Counter
import json
from pathlib import Path

FIXTURES = {"compact": (17009, "10x8"), "medium": (17010, "24x18"), "large": (17011, "40x30")}
PAIRS = {"cautious_direct": ("cautious", "direct"),
         "cautious_relay": ("cautious", "direct_relay"),
         "normal_relay": ("normal", "direct_relay")}
SELF = ("normal", "direct")
INIT = ("starter", "responder", "censored")
RESULT = ("lower", "upper", "censored")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(value, length):
    return isinstance(value, str) and len(value) == length and all(c in "0123456789abcdef" for c in value)


def counter(labels):
    return Counter(dict.fromkeys(labels, 0))


def keyspace(comparison):
    if comparison == "self_play":
        return {(profile, profile, cap, fog, first, 0)
                for profile in SELF for cap in (False, True)
                for fog in (False, True) for first in (0, 1)}
    lower, upper = PAIRS[comparison]
    return {(lower, upper, True, fog, first, adapted)
            for fog in (False, True) for first in (0, 1) for adapted in (0, 1)}


def read_games(root, commit):
    require(digest(commit, 40), "invalid source commit")
    expected_folders = {f"ai-initiative-{p}-{s}" for p in (*PAIRS, "self_play") for s in FIXTURES}
    require({p.name for p in root.iterdir() if p.is_dir() and p.name.startswith("ai-initiative-")}
            == expected_folders, "missing or extra matrix artifacts")
    cells, initial = {}, {}
    for comparison in (*PAIRS, "self_play"):
        for fixture, (seed, dims) in FIXTURES.items():
            folder = root / f"ai-initiative-{comparison}-{fixture}"
            require((folder / "commit.txt").read_text().strip() == commit, f"wrong commit: {folder}")
            expected = keyspace(comparison)
            rows = [json.loads(x) for x in (folder / "games.jsonl").read_text().splitlines() if x.strip()]
            require(len(rows) == len(expected), f"wrong row count: {folder}")
            games = {}
            for r in rows:
                require(r["fixture"] == fixture and r["comparison"] == comparison and
                        type(r["seed"]) is int and r["seed"] == seed and r["dims"] == dims and
                        r["weather"] == "clear" and r["map"] == 0, "wrong fixture")
                require(type(r["balanced"]) is bool and type(r["fog"]) is bool and
                        all(type(r[k]) is int for k in ("first", "adapted_side", "winner")), "wrong record types")
                key = (r["lower_candidate"], r["upper_candidate"], r["balanced"], r["fog"],
                       r["first"], r["adapted_side"])
                require(key in expected and key not in games, f"unexpected or duplicate game: {key}")
                lower, upper, cap, fog, first, adapted = key
                winner = r["winner"]
                require(winner in (-1, 0, 1), "invalid winner")
                outcome = "censored" if winner == -1 else ("adapted_win" if winner == adapted else "baseline_win")
                initiative = "censored" if winner == -1 else ("starter" if winner == first else "responder")
                require(r["outcome"] == outcome and r["initiative_outcome"] == initiative, "wrong outcome")
                require(r["stop"] in (("idle", "phase_cap") if winner == -1 else ("victory",)), "invalid stop")
                require(digest(r["initial_sha256"], 64) and digest(r["final_sha256"], 64), "bad state hash")
                ik = (fixture, cap, fog, first)
                require(initial.setdefault(ik, r["initial_sha256"]) == r["initial_sha256"],
                        f"initial state differs across policies: {ik}")
                trace = r["opening_trace"]
                require(isinstance(trace, list) and bool(trace) and trace[0]["side"] == first and
                        type(trace[0]["orders"]) is int and trace[0]["orders"] >= 0 and
                        (not cap or trace[0]["orders"] <= 3), "invalid opening trace")
                urgent = r["urgent_relays"]
                require(isinstance(urgent, list) and len(urgent) == 2 and
                        all(type(x) is int and x >= 0 for x in urgent), "invalid relay counts")
                for side in (0, 1):
                    policy = upper if side == adapted else lower
                    require(policy == "direct_relay" or urgent[side] == 0, "unexpected experimental relay action")
                games[key] = r
            require(set(games) == expected, f"incomplete matrix cell: {folder}")
            cells[comparison, fixture] = games
    require(sum(map(len, cells.values())) == 120 and len(initial) == 24, "incomplete experiment")
    return cells


def summarize(cells, commit):
    comparisons, controls = [], []
    for comparison, (lower, upper) in PAIRS.items():
        for fixture in (*FIXTURES, "all"):
            selected = [f for f in FIXTURES if fixture in (f, "all")]
            results, initiative = counter(RESULT), counter(INIT)
            pairs = counter(("lower_sweep", "upper_sweep", "split", "censored"))
            fog_results = {str(f): counter(RESULT) for f in (False, True)}
            for f in selected:
                games = cells[comparison, f]
                for fog in (False, True):
                    for first in (0, 1):
                        outcomes = []
                        for adapted in (0, 1):
                            r = games[lower, upper, True, fog, first, adapted]
                            result = "censored" if r["winner"] == -1 else ("upper" if r["winner"] == adapted else "lower")
                            results[result] += 1
                            fog_results[str(fog)][result] += 1
                            initiative[r["initiative_outcome"]] += 1
                            outcomes.append(result)
                        pair = "censored" if "censored" in outcomes else (
                            outcomes[0] + "_sweep" if outcomes[0] == outcomes[1] else "split")
                        pairs[pair] += 1
            comparisons.append(dict(comparison=comparison, fixture=fixture, lower=lower, upper=upper,
                                    wins=dict(results), initiative=dict(initiative), pairs=dict(pairs),
                                    fog={k: dict(v) for k, v in fog_results.items()}))
    for profile in SELF:
        for fixture in (*FIXTURES, "all"):
            selected = [f for f in FIXTURES if fixture in (f, "all")]
            off, on = counter(INIT), counter(INIT)
            transitions = counter(("same", "starter_to_responder", "responder_to_starter", "censored"))
            for f in selected:
                games = cells["self_play", f]
                for fog in (False, True):
                    for first in (0, 1):
                        a = games[profile, profile, False, fog, first, 0]["initiative_outcome"]
                        b = games[profile, profile, True, fog, first, 0]["initiative_outcome"]
                        off[a] += 1
                        on[b] += 1
                        transition = "censored" if "censored" in (a, b) else ("same" if a == b else a + "_to_" + b)
                        transitions[transition] += 1
            controls.append(dict(profile=profile, fixture=fixture, cap_off=dict(off), cap_on=dict(on),
                                 matched_transitions=dict(transitions)))
    return dict(commit=commit, records=120, nonadjacent_games=72, identical_policy_games=48,
                comparisons=comparisons, controls=controls)


def markdown(report):
    lines = ["## Initiative experiment", "", f"Source commit: `{report['commit']}`", "",
             "120 validated records: 72 nonadjacent games and 48 identical-policy controls.", "",
             "| Matchup | Size | Lower wins | Upper wins | Censored |", "|---|---|---:|---:|---:|"]
    for c in report["comparisons"]:
        w = c["wins"]
        lines.append(f"| {c['lower']} / {c['upper']} | {c['fixture']} | {w['lower']} | {w['upper']} | {w['censored']} |")
    lines.extend(["", "| Identical policy | Size | Cap off: starter/responder/censored | Cap on: starter/responder/censored | Starter → responder | Responder → starter |",
                  "|---|---|---|---|---:|---:|"])
    for c in report["controls"]:
        a, b, t = c["cap_off"], c["cap_on"], c["matched_transitions"]
        lines.append(f"| {c['profile']} | {c['fixture']} | {a['starter']}/{a['responder']}/{a['censored']} | {b['starter']}/{b['responder']}/{b['censored']} | {t['starter_to_responder']} | {t['responder_to_starter']} |")
    lines.extend(["", "Same-seed deterministic bot outcomes; not a human PvP or difficulty certification. Censored games are never wins. No rule change is implied.", ""])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    report = summarize(read_games(args.artifacts, args.commit), args.commit)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
    (args.output / "summary.md").write_text(markdown(report))
    print(markdown(report))


if __name__ == "__main__":
    main()
