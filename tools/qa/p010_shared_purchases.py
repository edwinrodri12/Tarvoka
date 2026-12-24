#!/usr/bin/env python3
"""Give the frozen P0-10 AI the purchase list of the current game.

The paired benchmark compares two implementations of the same decisions and
requires identical final states. Which units a side may buy, and in which
order, is a rule of the game that changed with the final infantry list. Both
arms must therefore buy with the same function. Everything else in the frozen
file stays byte for byte as it was.

Usage: p010_shared_purchases.py <frozen BasicAI.gd> <current BasicAI.gd>
"""
import re
import sys
from pathlib import Path

NAME = "_produce_modern_reinforcements"
PLANNER = 'const CampPlanner = preload("res://scripts/core/CampPlanner.gd")\n'


def body(text):
    found = re.findall(r"^static func " + NAME + r"\(.*?(?=^\S)", text, re.M | re.S)
    if len(found) != 1:
        raise SystemExit("expected one %s, found %d" % (NAME, len(found)))
    return found[0]


def adapt(frozen, current):
    old, new = body(frozen), body(current)
    if old.splitlines()[0] != new.splitlines()[0]:
        raise SystemExit("the purchase function changed its signature")
    if "const CampPlanner" in frozen or PLANNER not in current:
        raise SystemExit("unexpected camp planner declaration")
    anchor = 'const SupplyStrategy = preload("res://scripts/core/SupplyStrategy.gd")\n'
    if frozen.count(anchor) != 1:
        raise SystemExit("frozen preloads changed")
    return frozen.replace(old, new, 1).replace(anchor, anchor + PLANNER, 1)


if __name__ == "__main__":
    path = Path(sys.argv[1])
    path.write_text(adapt(path.read_text(encoding="utf-8"), Path(sys.argv[2]).read_text(encoding="utf-8")), encoding="utf-8", newline="\n")
