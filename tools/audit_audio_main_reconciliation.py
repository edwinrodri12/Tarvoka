#!/usr/bin/env python3
"""Verify every tracked path of the manually reconciled audio + main tree.
No checkout, mutation, merge or promotion is performed by this verifier.
"""
import argparse
import json
import subprocess
from pathlib import Path

def git(*args):
    return subprocess.check_output(["git", *args])

def inventory(ref):
    rows = {}
    for raw in git("ls-tree", "-r", "-z", ref).split(b"\0"):
        if not raw:
            continue
        meta, name = raw.split(b"\t", 1)
        mode, kind, sha = meta.decode("ascii").split()
        name = name.decode("utf-8")
        assert name not in rows, name
        rows[name] = mode + ":" + sha
    return rows

def audit(m, current):
    assert m["schema"] == 1
    refs = m["refs"]
    for key, ref in refs.items():
        assert git("rev-parse", ref).decode().strip() == ref, key
        assert git("rev-parse", ref + "^{tree}").decode().strip() == m["trees"][key], key
    b, a, n, c = [inventory(refs[k]) for k in ("base", "audio", "main", "candidate")]
    paths = sorted(set(b) | set(a) | set(n) | set(c))
    stats = dict(paths=len(paths), main_only=0, audio_only=0, shared=0, additional=0)
    exceptions, additional = {}, {}
    for p in paths:
        bv, av, nv, cv = b.get(p), a.get(p), n.get(p), c.get(p)
        ac, nc = av != bv, nv != bv
        if ac and nc:
            stats["shared"] += 1
            assert cv is not None, ("missing shared path", p)
            exceptions[p] = dict(base=bv, audio=av, main=nv, candidate=cv)
        elif ac or nc:
            stats["audio_only" if ac else "main_only"] += 1
            if cv != (av if ac else nv):
                assert cv is not None, ("lost one-sided source", p)
                exceptions[p] = dict(base=bv, audio=av, main=nv, candidate=cv)
        elif cv != bv:
            assert bv is None and cv is not None, ("unexpected unrelated modification", p)
            stats["additional"] += 1
            additional[p] = cv
    assert stats == m["stats"], (stats, m["stats"])
    assert exceptions == m["exceptions"], "unexpected reconciled paths or content"
    assert additional == m["additional"], "unexpected extra paths or content"
    parent_line = git("rev-list", "--parents", "-n", "1", current).decode().split()
    assert parent_line[1:] == [refs["candidate"], refs["main"]], parent_line
    assert subprocess.run(["git", "merge-base", "--is-ancestor", refs["main"], current]).returncode == 0
    now = inventory(current)
    changed = sorted(p for p in set(now) | set(c) if now.get(p) != c.get(p))
    assert changed == sorted(m["merge_only"]), changed
    assert all(p in now for p in changed)
    return dict(status="PASS_FULL_TREE_AND_MERGE_ANCESTRY", source_commit=parent_line[0],
                parents=parent_line[1:], verified_candidate=refs["candidate"],
                candidate_tree=m["trees"]["candidate"], stats=stats,
                reconciled_paths=len(exceptions), added_paths=len(additional),
                merge_only=changed, main_promoted=False)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("manifest", type=Path)
    p.add_argument("--current", default="HEAD")
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    receipt = audit(json.loads(args.manifest.read_text()), args.current)
    args.output.write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))

if __name__ == "__main__":
    main()
