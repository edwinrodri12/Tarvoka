"""Offline campaign design contract; not a playable-mission test.
Run: python3 tools/qa_campaign_chapters.py [path]
"""
import re
import json
import sys
import unittest
from pathlib import Path

FACTIONS = {"Alianza Norte", "Pacto Escarlata", "Unión Verde",
            "Confederación Solar", "Sindicato Violeta", "Legión Ámbar",
            "Dominio Turquesa", "Orden Ónix"}
SPECIAL = {38: "Alianza Norte + Pacto Escarlata",
           49: "Coalición dinámica", 50: "Coalición dinámica"}

def validate(source):
    errors = []
    ids, titles, seen = [], set(), set()
    for line in source.splitlines():
        if not re.match(r"^\|\s*\d+\s*\|", line):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) != 4:
            errors.append("Malformed chapter row: " + line)
            continue
        number, title, faction, objective = cells
        n = int(number)
        ids.append(n)
        if number != f"{n:02d}":
            errors.append(f"Noncanonical ID: {number}")
        key = title.casefold()
        if not title or key in titles:
            errors.append(f"Missing or duplicate title: {n}")
        titles.add(key)
        if not objective:
            errors.append(f"Missing objective: {n}")
        if n in SPECIAL:
            if faction != SPECIAL[n]:
                errors.append(f"Unexpected special faction: {n}")
        elif faction not in FACTIONS:
            errors.append(f"Unknown faction: {n}")
        else:
            seen.add(faction)
    if ids != list(range(1, 51)):
        errors.append("Expected ordered chapter IDs 01–50 exactly once")
    if seen != FACTIONS:
        errors.append("Not all eight official factions represented")
    return errors

def chapter_rows(source):
    return [[c.strip() for c in line.strip().strip("|").split("|")]
            for line in source.splitlines() if re.match(r"^\|\s*\d+\s*\|", line)]


def gd_array(source, name):
    """Read a literal array only. Fail closed on expressions or changed schema."""
    match = re.search(r"(?m)^(?:const|static\s+var)\s+" + re.escape(name) + r"\s*(?::=|=)\s*(\[[\s\S]*?\])", source)
    if not match:
        raise ValueError("Missing literal array " + name)
    # GDScript permits trailing commas; JSON does not.
    raw = re.sub(r",\s*\]", "]", match.group(1))
    result = json.loads(raw)
    if not isinstance(result, list):
        raise ValueError("Expected array " + name)
    return result


def runtime_contract(story, menu, style):
    errors = validate(story)
    if errors:
        return errors
    try:
        titles = gd_array(menu, "CHAPTERS")
        faction_ids = gd_array(menu, "FACTION_BY_CHAPTER")
        faction_specs = gd_array(style, "FACTIONS")
        if not all(isinstance(spec, dict) for spec in faction_specs):
            return ["Malformed official faction table"]
        names = [spec.get("name") for spec in faction_specs]
    except (ValueError, TypeError) as exc:
        return ["Runtime chapter arrays invalid: " + str(exc)]
    if len(names) != 8 or not all(isinstance(n, str) for n in names) or set(names) != FACTIONS:
        errors.append("Official faction table must contain exactly the eight approved factions")
    if len(titles) != 50 or len(faction_ids) != 50:
        errors.append("Runtime chapter/faction arrays must both contain 50 entries")
        return errors
    for n, title, faction, objective in chapter_rows(story):
        idx = int(n)-1
        if titles[idx] != title:
            errors.append(f"C{n} runtime title differs from narrative")
        expected = -1 if faction == "Coalición dinámica" else (
            names.index("Alianza Norte") if faction == SPECIAL[38] and "Alianza Norte" in names
            else names.index(faction) if faction in names else None)
        if type(faction_ids[idx]) is not int or faction_ids[idx] != expected:
            errors.append(f"C{n} runtime faction differs from narrative")
    return errors


class ContractTests(unittest.TestCase):
    def fixture(self):
        factions = sorted(FACTIONS)
        return "\n".join(f"| {n:02d} | Title {n} | {SPECIAL.get(n, factions[n % 8])} | Objective |" for n in range(1, 51))

    def test_valid(self):
        self.assertEqual(validate(self.fixture()), [])

    def test_missing(self):
        self.assertTrue(validate("\n".join(self.fixture().splitlines()[:-1])))

    def test_duplicate(self):
        self.assertTrue(validate(self.fixture().replace("| 02 |", "| 01 |")))

    def test_unknown_faction(self):
        self.assertTrue(validate(self.fixture().replace("Alianza Norte", "Unknown", 1)))

    def test_missing_objective(self):
        self.assertTrue(validate(self.fixture().replace("| Objective |", "| |", 1)))

    def test_duplicate_title(self):
        self.assertTrue(validate(self.fixture().replace("| Title 2 |", "| Title 1 |")))

    def runtime_fixture(self):
        names = sorted(FACTIONS)
        rows = chapter_rows(self.fixture())
        ids = [-1 if r[2] == "Coalición dinámica" else names.index("Alianza Norte") if r[2] == SPECIAL[38] else names.index(r[2]) for r in rows]
        menu = "const CHAPTERS = " + json.dumps([r[1] for r in rows]) + "\nconst FACTION_BY_CHAPTER = " + json.dumps(ids)
        style = "const FACTIONS = " + json.dumps([{"name": n} for n in names])
        return menu, style

    def test_runtime_match(self):
        menu, style = self.runtime_fixture()
        self.assertEqual(runtime_contract(self.fixture(), menu, style), [])

    def test_runtime_title_drift(self):
        menu, style = self.runtime_fixture()
        self.assertTrue(runtime_contract(self.fixture(), menu.replace("Title 2", "Changed 2", 1), style))

    def test_runtime_faction_drift(self):
        menu, style = self.runtime_fixture()
        ids = gd_array(menu, "FACTION_BY_CHAPTER")
        ids[0] = (ids[0]+1) % 8
        menu = menu.split("const FACTION_BY_CHAPTER")[0] + "const FACTION_BY_CHAPTER = " + json.dumps(ids)
        self.assertTrue(runtime_contract(self.fixture(), menu, style))

    def test_runtime_coalition_drift(self):
        menu, style = self.runtime_fixture()
        ids = gd_array(menu, "FACTION_BY_CHAPTER")
        ids[48] = 0
        menu = menu.split("const FACTION_BY_CHAPTER")[0] + "const FACTION_BY_CHAPTER = " + json.dumps(ids)
        self.assertTrue(runtime_contract(self.fixture(), menu, style))

    def test_runtime_missing_array(self):
        _, style = self.runtime_fixture()
        self.assertTrue(runtime_contract(self.fixture(), "", style))

    def test_runtime_missing_official_faction(self):
        menu, style = self.runtime_fixture()
        specs = gd_array(style, "FACTIONS")[:-1]
        self.assertTrue(runtime_contract(self.fixture(), menu, "const FACTIONS = " + json.dumps(specs)))

if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(ContractTests)
    if not unittest.TextTestRunner().run(suite).wasSuccessful():
        sys.exit(1)
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "CAMPAIGN_STORY_50.md"
    root = Path(__file__).resolve().parents[1]
    errors = runtime_contract(path.read_text(encoding="utf-8"),
                              (root / "scripts/ui/StoryChapterMenu.gd").read_text(encoding="utf-8"),
                              (root / "scripts/ui/VisualStyle.gd").read_text(encoding="utf-8"))
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        sys.exit(1)
    print("PASS: 50 ordered chapter IDs, 50 runtime titles and official faction assignments")
