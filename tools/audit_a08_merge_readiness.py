"""Read-only merge readiness evidence for pinned A08 and current main commits.
Never updates any remote ref. A conflicting tree is evidence, not a candidate.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import re
import tempfile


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


WORKFLOW=".github/workflows/tarvoka-3d-pages.yml"

def exact_workflow_resolution(common, main, original, candidate, merged, raw):
    # Accept only the exact known conflict and no other path or file mode.
    stages=[]
    for line in raw.splitlines()[1:]:
        match=re.fullmatch(r"(100644) ([0-9a-f]{40}) ([123])\t(.+)",line)
        if match:stages.append(match.groups())
    assert len(stages)==3 and {s[2] for s in stages}=={"1","2","3"}
    assert all(s[3]==WORKFLOW for s in stages)
    assert raw.count("CONFLICT (content): Merge conflict in "+WORKFLOW)==1
    assert len([l for l in raw.splitlines() if l.startswith("CONFLICT")])==1
    def file(ref):return git("show",ref+":"+WORKFLOW).stdout
    base=file(common).splitlines(keepends=True)
    current=file(main).splitlines(keepends=True)
    expected=file(original)
    actual=file(candidate)
    i=j=0
    blocks=[]
    while i<len(base) and j<len(current):
        if base[i]==current[j]:
            i+=1;j+=1
            continue
        start=j
        while j<len(current) and current[j]!=base[i]:j+=1
        assert j<len(current),"main deleted or replaced existing workflow lines"
        blocks.append((base[i],b"".join(current[start:j]),j-start))
    assert i==len(base) and j==len(current)
    assert [n for _,_,n in blocks]==[10,66]
    assert [anchor.strip() for anchor,_,_ in blocks]==[
        b"rm -rf hq-android-v15",
        b"- name: Verify A07 is the actual native fighter in unified WebGL"]
    for anchor,addition,n in blocks:
        assert expected.count(anchor)==1 and addition not in expected
        expected=expected.replace(anchor,addition+anchor,1)
    assert expected==actual,"reconciled file is not exact original plus both M03 blocks"
    for ref,stage in [(common,"1"),(main,"2"),(candidate,"3")]:
        mode,kind,oid=tree(ref)[os.fsencode(WORKFLOW)]
        assert (mode,kind)==("100644","blob")
        assert next(s[1] for s in stages if s[2]==stage)==oid
    oid=tree(candidate)[os.fsencode(WORKFLOW)][2]
    with tempfile.TemporaryDirectory() as temp:
        env=dict(os.environ,GIT_INDEX_FILE=str(Path(temp)/"index"))
        def idx(*args):
            return subprocess.run(["git",*args],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
        idx("read-tree",merged)
        idx("update-index","--cacheinfo","100644,"+oid+","+WORKFLOW)
        resolved=idx("write-tree").stdout.decode().strip()
    assert git("show",resolved+":"+WORKFLOW).stdout==actual
    return resolved,{"path":WORKFLOW,"blob":oid,"original_candidate":original,"inserted_lines":76,"blocks":[10,66],"automatic_conflict_tree":merged}


def audit(main, candidate, resolve_from=None):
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
        if resolve_from is None:return result
        assert conflicts_possible=={os.fsencode(WORKFLOW)},describe(conflicts_possible)
        merged,proof=exact_workflow_resolution(common,main,resolve_from,candidate,merged,raw)
        result["resolution_verified"]=True
        result["resolution"]=proof
        result["resolved_tree"]=merged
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
    parser.add_argument("--resolve-last-from")
    args = parser.parse_args()
    for ref in [args.main, *args.candidate]:
        assert len(ref) == 40 and git("rev-parse", ref).stdout.decode().strip() == ref
    results = [audit(args.main,c,args.resolve_last_from if i==len(args.candidate)-1 else None) for i,c in enumerate(args.candidate)]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps({"main":args.main,"results":results}, indent=2)+"\n")
    for row in results:
        print(row["candidate"], "CLEAN" if row["clean"] else ("EXACT RESOLUTION" if row.get("resolution_verified") else "CONFLICT"),
              row["main_paths"], row["candidate_paths"], row["different_overlap"])
    # Record every result, even if no candidate can be safely merged.
    print("PASS A08 PINNED MERGE AUDIT: no remote ref changes")


if __name__ == "__main__":
    main()
