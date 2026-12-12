"""Read-only merge readiness evidence for pinned A08 and current main commits.
Never updates any remote ref. A conflicting tree is evidence, not a candidate.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess


def git(*args, check=True, input=None):
    return subprocess.run(["git", *args], input=input, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, check=check)


def tree(ref):
    result = {}
    for entry in git("ls-tree", "-rz", "--full-tree", ref).stdout.split(b"\0"):
        if not entry:
            continue
        meta, path = entry.split(b"\t", 1)
        mode, kind, oid = meta.decode("ascii").split()
        assert path not in result
        result[path] = (mode, kind, oid)
    return result


def change_paths(base, side):
    return {p for p in base.keys() | side.keys() if base.get(p) != side.get(p)}


def describe(paths):
    return [os.fsdecode(p) for p in sorted(paths)]


def audit(main, candidate):
    common = git("merge-base", main, candidate).stdout.decode().strip()
    b, m, c = tree(common), tree(main), tree(candidate)
    left, right = change_paths(b, m), change_paths(b, c)
    overlap = left & right
    conflicts_possible = {p for p in overlap if m.get(p) != c.get(p)}
    proc = git("merge-tree", "--write-tree", "--messages", main, candidate, check=False)
    assert proc.returncode in (0, 1), proc.stderr.decode(errors="replace")
    raw = proc.stdout.decode(errors="replace")
    merged = raw.splitlines()[0]
    assert len(merged) == 40 and git("cat-file", "-t", merged).stdout.strip() == b"tree"
    result = {"main":main, "candidate":candidate, "merge_base":common,
              "main_paths":len(left), "candidate_paths":len(right),
              "overlap":describe(overlap), "different_overlap":describe(conflicts_possible),
              "merge_tree":merged, "clean":proc.returncode == 0,
              "merge_messages":raw}
    if proc.returncode:
        return result
    t = tree(merged)
    expected_exact = (b.keys() | m.keys() | c.keys()) - conflicts_possible
    for p in expected_exact:
        expected = c.get(p) if p in right else m.get(p)
        assert t.get(p) == expected, ("lost or changed blob", os.fsdecode(p))
    unexpected = t.keys() - (b.keys() | m.keys() | c.keys())
    assert not unexpected, describe(unexpected)
    result["exact_paths_checked"] = len(expected_exact)
    result["main_only_paths_verified"] = len(left - right)
    result["candidate_only_paths_verified"] = len(right - left)
    # Produce an inspectable patch for each shared, automatically merged path.
    result["shared_patches"] = {
        os.fsdecode(p): {
            "from_main":git("diff", main, merged, "--", os.fsdecode(p)).stdout.decode(errors="replace"),
            "from_candidate":git("diff", candidate, merged, "--", os.fsdecode(p)).stdout.decode(errors="replace")}
        for p in sorted(conflicts_possible)}
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--main", required=True)
    parser.add_argument("--candidate", action="append", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    for ref in [args.main, *args.candidate]:
        assert len(ref) == 40 and git("rev-parse", ref).stdout.decode().strip() == ref
    results = [audit(args.main, c) for c in args.candidate]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps({"main":args.main,"results":results}, indent=2)+"\n")
    for row in results:
        print(row["candidate"], "CLEAN" if row["clean"] else "CONFLICT",
              row["main_paths"], row["candidate_paths"], row["different_overlap"])
    # Record every result, even if no candidate can be safely merged.
    print("PASS A08 PINNED MERGE AUDIT: no remote ref changes")


if __name__ == "__main__":
    main()
