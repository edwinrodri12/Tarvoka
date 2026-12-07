"""Prepare an isolated real Studio WebGL export, not a substitute for Pages.

Reuse the actual publication identity and menu code; no Godot model or
runtime files are modified. Only temporary export configuration is changed.
"""
import argparse
import hashlib
import html
import json
import re
import subprocess
import textwrap
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
SOURCES=[
    'scripts/ui/A08BomberV1.gd',
    'scripts/ui/A08InspectionFinishV110.gd',
    'scripts/ui/A08ExhaustInspectionReview.gd',
    'scripts/ui/A08NeutralPanelFinishReview.gd',
    'scripts/ui/BastionStudioAdapter.gd',
    'scenes/UnitArtStudioWeb.tscn',
    'tools/check_a08_shared_webgl.cjs',
    '.github/workflows/tarvoka-3d-pages.yml',
]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def section(start,end):
    source=WORKFLOW.read_text()
    assert source.count(start)==source.count(end)==1,'Ambiguous actual publication block'
    a=source.index(start)
    return textwrap.dedent(source[a:source.index(end,a)])


def prepare():
    project=ROOT/'project.godot'
    s=project.read_text()
    key='run/main_scene="res://scenes/Main.tscn"'
    assert s.count(key)==1
    s=s.replace(key,'run/main_scene="res://scenes/UnitArtStudioWeb.tscn"')
    cull='limits/spatial_indexer/threaded_cull_minimum_instances='
    assert cull not in s and s.count('[rendering]\n')==1
    s=s.replace('[rendering]\n','[rendering]\n'+cull+'1000000\n')
    project.write_text(s)
    # Same Godot 4.3 single-thread Web preset as production; intentionally
    # export the actual complete native project, including dynamic resources.
    preset=ROOT/'export_presets.cfg'
    assert 'name="Web Studio"' not in preset.read_text()
    with preset.open('a') as f:
        f.write("""
[preset.1]
name="Web Studio"
platform="Web"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="assets/art_studio_revision.txt"
exclude_filter="tests/*,build/*"
export_path="build/web/index.html"
patches=PackedStringArray()
encryption_include_filters=""
encryption_exclude_filters=""
seed=0
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.1.options]
custom_template/debug=""
custom_template/release=""
variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=true
html/export_icon=false
html/custom_html_shell=""
html/head_include=""
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=false
progressive_web_app/enabled=false
""")
    (ROOT/'build/web').mkdir(parents=True,exist_ok=True)
    (ROOT/'build/qa/a08-neutral-exact-webgl').mkdir(parents=True,exist_ok=True)


def receipt(expected):
    commit=subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip()
    assert commit==expected and re.fullmatch('[a-f0-9]{40}',commit)
    root=ROOT/'build/web'
    for n in ['index.html','index.js','index.pck','index.wasm']:
        assert (root/n).is_file() and (root/n).stat().st_size>100
    info={'source_commit':commit,'bundle_sha256':digest(root/'index.pck'),'scope':'isolated-native-exact-checkout'}
    exec(section("          bomber_source = Path(","          landing_adapter = Path("),
         dict(Path=Path,hashlib=hashlib,re=re,info=info))
    assert info['a08_neutral_review']=='neutral-v1'
    assert info['a08_engine_macro']=='rear-pair-v1'
    assert info['a08_exhaust_review']=='conformal-v1'
    env=dict(info=info,html=html)
    exec(section('          a08_modes = [','          viewer.write_text(page.replace('),env)
    viewer=root/'index.html'
    page=viewer.read_text()
    assert page.count('</body>')==1
    # Shell scaffolding only: same catalog selector and actual extracted menu.
    # The Godot runtime, loaded model, and shared native scene remain real.
    nav='<nav aria-label="Navegacion TARVOKA Estudio 3D"><a href="batalla/">Batalla 3D</a></nav>'
    badge='<div id="tarvoka-engineer-build">Prueba aislada · '+commit[:12]+' · <a href="?unidad=a08" aria-label="Revisar A08 en el mismo visor">A08</a></div>'
    viewer.write_text(page.replace('</body>',nav+badge+env['a08_menu']+env['a02_menu']+'\n</body>'))
    (root/'studio-version.json').write_text(json.dumps(info,indent=2)+'\n')
    out=ROOT/'build/qa/a08-neutral-exact-webgl'
    hashes={p:digest(ROOT/p) for p in SOURCES}
    for p,h in hashes.items():
        # Independently verify against the exact Git object, not a modified
        # working tree or generated manifest claiming a source commit.
        data=subprocess.check_output(['git','show',commit+':'+p])
        assert hashlib.sha256(data).hexdigest()==h,p
    (out/'source-receipt.json').write_text(json.dumps({'manifest':info,'source_sha256':hashes,'files':{n:digest(root/n) for n in ['index.html','index.js','index.pck','index.wasm']}},indent=2))
    print('PASS isolated native export source identity',commit,info['bundle_sha256'])


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('phase',choices=['prepare','receipt'])
    p.add_argument('--source')
    a=p.parse_args()
    prepare() if a.phase=='prepare' else receipt(a.source)
