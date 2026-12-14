#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import re

def add_link(filepath, href, label, tooltip, top=16):
    html = filepath.read_text(encoding='utf-8')
    assert html.count('</body>') == 1, filepath
    link = (
        '<nav aria-label="Navegacion TARVOKA Estudio 3D" '
        f'style="position:fixed;left:16px;top:{top}px;z-index:1000;'
        'font:700 14px system-ui,Arial,sans-serif">'
        f'<a href="{href}" title="{tooltip}" '
        'style="display:inline-block;padding:12px 16px;'
        'border:2px solid #e1c275;border-radius:9px;'
        'background:#111d2e;color:#ffe5a0;'
        'box-shadow:0 4px 15px #0009;text-decoration:none">'
        f'{label}</a></nav>'
    )
    filepath.write_text(
        html.replace('</body>', link + '\n</body>'),
        encoding='utf-8'
    )

add_link(Path('build/web/index.html'),
         'batalla/', 'BATALLA 3D · MAPAS Y COMBATE',
         'Abre el mapa 3D interactivo, terreno y ordenes confirmadas')
# G09 V32 now loads natively from the main catalogue and the same
# Godot SubViewport as all buildings; /tanque/ stays as archival QA.
add_link(Path('build/web/batalla/index.html'),
         '../', 'VOLVER AL ESTUDIO · UNIDADES Y EDIFICIOS',
         'Volver al Estudio principal con Cuartel General V11')
add_link(Path('build/web/batalla/index.html'),
         '../tanque/', 'TANQUE G09 V32 · MODELO REAL',
         'G09 V32 · revisar movimiento, torreta, disparos, daños e impactos sin APK', 76)
add_link(Path('build/web/tanque/index.html'),
         '../', 'VOLVER AL ESTUDIO · UNIDADES Y EDIFICIOS',
         'Abrir Cuartel General y facciones')
add_link(Path('build/web/tanque/index.html'),
         '../batalla/', 'BATALLA 3D · MAPAS Y COMBATE',
         'Ver terreno y combate en 3D', 76)
add_link(Path('build/web/index.html'),
         'batalla-g09/', 'BATALLA G09 V32 · JUGABLE',
         'Prueba G09 V25 final con LOD invisible: sin cambios de silueta entre distancias', 136)
add_link(Path('build/web/batalla/index.html'),
         '../batalla-g09/', 'PROBAR G09 V32 EN BATALLA',
         'Comprobar mismo diseño V25 al acercar, alejar y activar ECO', 136)
add_link(Path('build/web/tanque/index.html'),
         '../batalla-g09/', 'G09 V32 · PARTIDA REAL',
         'Abrir G09 V25 uniforme en batalla real, incluso en modo ECO', 136)
add_link(Path('build/web/batalla-g09/index.html'),
         '../', 'ESTUDIO · EDIFICIOS Y UNIDADES',
         'Regresar al Estudio TARVOKA')
add_link(Path('build/web/batalla-g09/index.html'),
         '../batalla/', 'MAPA 3D ACTUAL',
         'Volver al visor de terreno avanzado', 76)
add_link(Path('build/web/batalla-g09/index.html'),
         '../tanque/', 'G09 · REVISIÓN ARTÍSTICA',
         'Inspeccionar materiales de tanque V25 y escenarios V26', 136)
add_link(Path('build/web/index.html'),
         'apc/', 'BASTIÓN P06 V25 · MODELO ACTUAL',
         'Bastión V25 con las seis carcasas cerradas y controles de inspección', 196)
# Review link opens G16 inside THIS EXACT Godot scene, with a
# URL-selected native role, not a second copy of the 3D viewer.
add_link(Path('build/web/index.html'),
         '?unidad=g16', 'G16 V6 · REVISAR LOGÍSTICA 3D',
         'Ver manguera, rueda, facción y animaciones de G16 V6', 256)
add_link(Path('build/web/index.html'),
         '?unidad=a01', 'A01 V30 FINAL · DRON DE RECONOCIMIENTO',
         'Revisar nuevo dron sin armas, sensores y ocho facciones', 316)
fighter_source = Path('scripts/ui/UnitModels3D.gd').read_text()
if 'fighter_fx_revision' in fighter_source:
    version = re.search(r'const FIGHTER_CANDIDATE_REVISION: String\s*=\s*"([0-9.]+)"', fighter_source)
    assert version, 'A07 candidate revision is missing'
    add_link(Path('build/web/index.html'),
             '?unidad=a07', f'A07 V{version.group(1)} · CAZA EN REVISIÓN',
             'Inspeccionar el candidato, vuelo, facciones y daños', 376)
add_link(Path('build/web/tanque/index.html'),
         '../apc/', 'BASTIÓN P06 V25 · ACTUAL',
         'Inspeccionar Bastión V25 sin alterar G09 V32', 196)
add_link(Path('build/web/batalla/index.html'),
         '../apc/', 'BASTIÓN P06 V25 · MODELO ACTUAL',
         'Revisar los seis neumáticos completos y sus daños', 196)
add_link(Path('build/web/apc/index.html'),
         '../', 'ESTUDIO CENTRAL · BASTIÓN P06 V25',
         'Volver al Estudio TARVOKA con Bastión V25')
add_link(Path('build/web/apc/index.html'),
         '../tanque/', 'TANQUE G09 V32 · FINAL',
         'Inspeccionar el tanque terminado', 76)
add_link(Path('build/web/apc/index.html'),
         '../batalla/', 'MAPA Y BATALLA 3D',
         'Abrir el entorno y mapa de batalla', 136)
PY
if test -s /tmp/tarvoka-guard-navigation.py; then
  python3 /tmp/tarvoka-guard-navigation.py build/web/index.html
fi
grep -q 'BATALLA 3D' build/web/index.html
grep -q 'VOLVER AL ESTUDIO' build/web/batalla/index.html
# The G09 V32 is now selected natively inside the main Godot
# catalogue; no standalone-tank link is required on the homepage.
grep -q 'PASS UNIFIED STUDIO NAVIGATION:' /tmp/unified-menu-smoke.log
grep -q 'TankTrackAlignmentV31.apply' scripts/ui/UnitModels3D.gd
grep -q 'VOLVER AL ESTUDIO' build/web/tanque/index.html
grep -q 'BATALLA 3D' build/web/tanque/index.html
grep -q 'BATALLA G09 V32' build/web/index.html
grep -q 'G09 V32' build/web/batalla/index.html
grep -q 'G09 V32' build/web/tanque/index.html
grep -q 'ESTUDIO' build/web/batalla-g09/index.html
grep -q 'MAPA 3D ACTUAL' build/web/batalla-g09/index.html
grep -q 'BASTIÓN P06 V25 · MODELO ACTUAL' build/web/index.html
grep -Fq 'href="?unidad=g16"' build/web/index.html
grep -Fq 'href="?unidad=a01"' build/web/index.html
grep -Fq 'A01 V30 FINAL · DRON DE RECONOCIMIENTO' build/web/index.html
if grep -Fq 'fighter_fx_revision' scripts/ui/UnitModels3D.gd; then
  grep -Fq 'href="?unidad=a07"' build/web/index.html
  grep -Eq 'A07 V[0-9.]+ · CAZA EN REVISIÓN' build/web/index.html
fi
grep -Fq 'G16 V6 · REVISAR LOGÍSTICA 3D' build/web/index.html
grep -Fq "URLSearchParams(window.location.search)" scripts/ui/BastionStudioAdapter.gd
grep -Fq 'G16ServiceV6.has_model(model_root)' scripts/ui/BastionStudioAdapter.gd
grep -q 'BASTIÓN P06 V25 · ACTUAL' build/web/tanque/index.html
grep -q 'TANQUE G09 V32' build/web/apc/index.html
grep -q 'ESTUDIO CENTRAL · BASTIÓN P06 V25' build/web/apc/index.html
grep -q 'tarvoka-apc-build' build/web/apc/index.html
cmp -s build/web/index.pck build/web/apc/index.pck
cmp -s build/web/index.js build/web/apc/index.js
cmp -s build/web/index.wasm build/web/apc/index.wasm
touch build/web/.nojekyll
