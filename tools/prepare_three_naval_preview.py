"""Isolated browser test fixture: reuse exact production naval link expressions
and compact menu JS. No public deployment, no simulated Godot model or controls.
"""
from pathlib import Path
import hashlib
import html
import json
import re

root = Path("build/web")
publisher = Path("/tmp/tarvoka-three-naval-publisher.yml").read_text()
manifest_file = root / "studio-version.json"
info = json.loads(manifest_file.read_text())
def digest(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()
model = Path("scripts/ui/M06SubmarineV1.gd")
revision = re.findall(r'const REVISION: String = "([0-9.]+)"', model.read_text())
assert revision == ["1.5.8"]
assert 'func _m06_web_snapshot()' in Path("scripts/ui/BastionStudioAdapter.gd").read_text()
assert "res://scripts/ui/M06SubmarineV1.gd" in Path("scripts/ui/UnitModels3D.gd").read_text()
assert "res://scripts/ui/M06BattleActionsV1.gd" in Path("scripts/ui/BattleTerrain3D.gd").read_text()
info.update(m04_status="EN REVISION", m08_status="EN REVISION",
            m06_revision=revision[0], m06_entry="?unidad=m06",
            m06_source_sha256=digest(model),
            m06_combat_source_sha256=digest("scripts/ui/M06BattleActionsV1.gd"))
m02 = Path("scripts/ui/M02MissileBoatV1.gd")
m02_revision = re.findall(r'const REVISION: String = "([0-9.]+)"', m02.read_text())
assert m02_revision == ["1.4.6"]
info.update(m02_revision=m02_revision[0], m02_entry="?unidad=m02",
            m02_source_sha256=digest(m02))
info["preview_menu_scope"] = "isolated fixture using exact production naval links and compact JS; no public deployment"
assert info["bundle_sha256"] == digest(root / "index.pck")
links = []
for unit in ("m04", "m06", "m08", "m02"):
    lines = [l.strip() for l in publisher.splitlines()
             if f'href="?unidad={unit}"' in l and l.strip().startswith("+ (")
             and f"if '{unit}_revision' in info else ''" in l]
    assert len(lines) == 1, (unit, lines)
    # Exact trusted, checked-out expression with only info and html in scope.
    expression = lines[0][2:]
    assert expression.endswith(")")
    link = eval(expression, {"__builtins__": {}, "html": html}, {"info": info})
    assert link.count(f'href="?unidad={unit}"') == 1
    links.append(link)
scripts = re.findall(r'a02_menu = """(<script>[\s\S]*?</script>)"""', publisher)
assert len(scripts) == 1
# YAML indentation is not part of JS semantics. Use the exact script text
# from the reconciled publisher. Minimal nav fixture exercises its real DOM
# relocation; this is not a replica of the entire production catalogue.
page = root / "index.html"
source = page.read_text()
assert source.count("</body>") == 1
assert "tarvoka-a02-compact-nav" not in source and "tarvoka-engineer-build" not in source
nav = '<nav aria-label="Navegacion TARVOKA Estudio 3D"><a href="batalla/">Batalla</a></nav>'
badge = '<div id="tarvoka-engineer-build" style="position:fixed;z-index:1000">' + "".join(links) + '</div>'
page.write_text(source.replace("</body>", nav + badge + scripts[0] + "\n</body>"))
manifest_file.write_text(json.dumps(info, indent=2) + "\n")
print("PASS isolated exact naval link expressions and compact menu JS")
