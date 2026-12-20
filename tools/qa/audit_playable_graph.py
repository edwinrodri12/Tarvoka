"""Check literal Godot references and the Android preset, without importing assets."""
from pathlib import Path
import re
import subprocess
import json
import fnmatch
from collections import deque

ROOT = Path(__file__).resolve().parents[2]
FILES = set(subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0"))
FILES.discard("")
EXCLUDE = re.search(r'^exclude_filter="([^"]*)"', (ROOT / "export_presets.cfg").read_text(), re.M)[1].split(",")
# Only literal paths. Dynamic scenes, stream catalogs and generated resources
# need their own probes. Comments, test fixtures and save paths are excluded.
REFERENCE = re.compile(r'''(?:\b(?:preload|load)\(\s*|\bpath\s*=\s*|^\w[\w/]*=)["']\*?res://([^"']+)["']''',re.M)


def audit():
    roots = {"project.godot"} | {p for p in FILES if p.startswith("scenes/") and p.endswith(".tscn")}
    graph = {}
    missing = []
    for src in sorted(roots | {p for p in FILES if p.startswith("scripts/") and p.endswith((".gd", ".tres"))}):
        source = (ROOT / src).read_text()
        stripped = "\n".join(line for line in source.splitlines() if not line.lstrip().startswith("#"))
        graph[src] = sorted(set(REFERENCE.findall(stripped)))
        missing.extend([src, path] for path in graph[src] if path not in FILES)
    # Android can load campaign chapters dynamically, so include all of them.
    chapters = {f"scenes/CampaignChapter{i:02}.tscn" for i in range(1,51)}
    pending = deque(sorted(chapters | {"project.godot"}))
    seen = set()
    forbidden = []
    while pending:
        path = pending.popleft()
        if path in seen:
            continue
        seen.add(path)
        if any(fnmatch.fnmatchcase(path, pattern) for pattern in EXCLUDE):
            forbidden.append(path)
        pending.extend(graph.get(path, []))
    return dict(sources=len(graph), scenes=len(roots)-1, literal_edges=sum(map(len, graph.values())),
                main_and_chapters_closure=len(seen), missing=missing,
                missing_chapters=sorted(chapters-FILES), excluded_dependencies=forbidden)


if __name__ == "__main__":
    result = audit()
    print(json.dumps(result, ensure_ascii=False, indent=2))
    raise SystemExit(int(any(result[k] for k in ("missing","missing_chapters","excluded_dependencies"))))
