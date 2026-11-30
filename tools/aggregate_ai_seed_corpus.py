#!/usr/bin/env python3
"""Strict aggregation of actual Godot seed-corpus artifacts; no simulated outcomes."""
import argparse
from collections import Counter
import json
from pathlib import Path

SIZES = ("compact", "medium", "large")
DIMENSIONS = {"compact": "10x8", "medium": "24x18", "large": "40x30"}
OUTCOMES = ("first_win", "second_win", "censored")
PAIR_OUTCOMES = ("starter", "responder", "fixed_faction", "censored")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(value):
    return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def aggregate(root, expected_commit):
    expected = {(t, s, seed + t, fog, first)
                for t in range(4) for s in SIZES for seed in (74220, 38564)
                for fog in (False, True) for first in (0, 1)}
    games = {}
    map_hashes = {}
    for template in range(4):
        for size in SIZES:
            folder = root / f"seed-corpus-{template}-{size}"
            require((folder / "commit.txt").read_text().strip() == expected_commit,
                    f"wrong commit: {folder}")
            rows = [json.loads(line) for line in (folder / "games.jsonl").read_text().splitlines() if line.strip()]
            require(len(rows) == 8, f"expected 8 games: {folder}")
            for row in rows:
                require(row["template"] == template and row["size_name"] == size,
                        f"wrong matrix cell: {folder}")
                require(type(row["fog"]) is bool and type(row["first"]) is int
                        and type(row["seed"]) is int and type(row["winner"]) is int,
                        "incorrect record types")
                key = (template, size, row["seed"], row["fog"], row["first"])
                require(key in expected and key not in games, f"unexpected or duplicate game: {key}")
                winner = row["winner"]
                require(winner in (-1, 0, 1), f"invalid winner: {key}")
                outcome = "censored" if winner == -1 else ("first_win" if winner == row["first"] else "second_win")
                require(row["initiative_outcome"] == outcome, f"wrong outcome: {key}")
                require(row["urgent_relays"] == [0, 0], f"nonbaseline policy: {key}")
                require(digest(row["terrain_sha256"]), f"invalid terrain hash: {key}")
                map_key = key[:3]
                previous = map_hashes.setdefault(map_key, row["terrain_sha256"])
                require(previous == row["terrain_sha256"], f"changed terrain: {key}")
                games[key] = row
            require(len({v for k, v in map_hashes.items() if k[:2] == (template, size)}) == 2,
                    f"identical maps for both seeds: {folder}")
    require(set(games) == expected and len(map_hashes) == 24, "incomplete corpus")
    total = Counter({k: 0 for k in OUTCOMES})
    pairs = Counter({k: 0 for k in PAIR_OUTCOMES})
    cells = []
    for template in range(4):
        for size in SIZES:
            counts = Counter({k: 0 for k in OUTCOMES})
            paired = Counter({k: 0 for k in PAIR_OUTCOMES})
            for seed in (74220 + template, 38564 + template):
                for fog in (False, True):
                    a = games[template, size, seed, fog, 0]
                    b = games[template, size, seed, fog, 1]
                    counts.update((a["initiative_outcome"], b["initiative_outcome"]))
                    x, y = a["winner"], b["winner"]
                    result = "censored" if -1 in (x, y) else (
                        "fixed_faction" if x == y else ("starter" if x == 0 else "responder"))
                    paired[result] += 1
            total.update(counts)
            pairs.update(paired)
            cells.append({"template": template, "size": size, "games": dict(counts),
                          "initiative_pairs": dict(paired)})
    return {"commit": expected_commit, "games": dict(total), "initiative_pairs": dict(pairs),
            "map_configurations": len(map_hashes), "cells": cells}


def markdown(report):
    lines = ["## Seed-corpus results", "", f"Commit: `{report['commit']}`", "",
             "| Template | Size | Starter wins | Responder wins | Censored | Fixed-faction pairs |",
             "|---|---|---:|---:|---:|---:|"]
    for cell in report["cells"]:
        c, p = cell["games"], cell["initiative_pairs"]
        lines.append(f"| {cell['template']} | {DIMENSIONS[cell['size']]} | {c['first_win']} | {c['second_win']} | {c['censored']} | {p['fixed_faction']} |")
    c, p = report["games"], report["initiative_pairs"]
    lines.append(f"| **Total** | **24 maps** | **{c['first_win']}** | **{c['second_win']}** | **{c['censored']}** | **{p['fixed_faction']}** |")
    lines.extend(["", "Deterministic bot match outcomes; not a human PvP balance certification.", ""])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = aggregate(args.artifacts, args.commit)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "summary.json").write_text(json.dumps(result, indent=2) + "\n")
    (args.output / "summary.md").write_text(markdown(result))
    print(markdown(result))


if __name__ == "__main__":
    main()
