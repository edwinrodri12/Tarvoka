"""Prepare/finalize an isolated export of the actual shared native Studio.
Only run in the ephemeral CI checkout; never publish or change the game preset.
"""
import argparse
import hashlib
import html
import json
import os
from pathlib import Path
import re
import subprocess
import textwrap
from review_a08_pck import inspect_pack, SIX_MODE_EXTRA

ROOT=Path(__file__).resolve().parents[1]
os.chdir(ROOT)
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
OUT=ROOT/'build/web'
EVIDENCE=ROOT/'build/qa/a08-focal-export'


def exact_section(start,end):
    assert WORKFLOW.count(start)==1 and WORKFLOW.count(end)==1
    return textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source():
    actual=subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip()
    assert re.fullmatch('[a-f0-9]{40}',actual) and actual==os.environ['GITHUB_SHA']
    return actual


def prepare():
    source()
    assert not subprocess.check_output(['git','status','--porcelain','--untracked-files=no'],text=True)
    EVIDENCE.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    project=ROOT/'project.godot'
    value=project.read_text()
    old='run/main_scene="res://scenes/Main.tscn"'
    assert value.count(old)==1
    value=value.replace(old,'run/main_scene="res://scenes/UnitArtStudioWeb.tscn"')
    key='limits/spatial_indexer/threaded_cull_minimum_instances='
    assert '[rendering]\n' in value
    if key in value:
        value=re.sub(r'(?m)^'+re.escape(key)+r'.*$',key+'1000000',value)
    else:
        value=value.replace('[rendering]\n','[rendering]\n'+key+'1000000\n',1)
    project.write_text(value)
    preset=ROOT/'export_presets.cfg'
    preset.write_text("""[preset.0]

name="Web Studio"
platform="Web"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter=""
exclude_filter="tests/*,build/*,artifacts/*,tools/*,docs/*"
export_path="build/web/index.html"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
progressive_web_app/enabled=false
""")
    paths=sorted([*ROOT.glob('scripts/ui/A08*.gd'),ROOT/'scripts/ui/BastionStudioAdapter.gd',
       ROOT/'scenes/UnitArtStudioWeb.tscn', ROOT/'tools/check_a08_shared_webgl.cjs',
       ROOT/'tools/check_a08_ventral_webgl.cjs', ROOT/'tools/check_a08_rounded_profile_webgl.cjs', ROOT/'tools/check_a08_combined_sculpt_webgl.cjs', ROOT/'tools/check_a08_integral_webgl.cjs', ROOT/'tools/check_a08_integral_dorsal_webgl.cjs', ROOT/'tools/check_a08_integral_latches_webgl.cjs', ROOT/'tools/check_a08_integral_coated_webgl.cjs', ROOT/'tools/prepare_a08_production_focal_export.py', ROOT/'tools/check_a08_production_webgl.cjs', ROOT/'scripts/ui/UnitModels3D.gd', ROOT/'tools/review_a08_pck.py', ROOT/'.github/workflows/tarvoka-3d-pages.yml'])
    (EVIDENCE/'source.sha256').write_text(''.join(f'{sha(p)}  {p.relative_to(ROOT)}\n' for p in paths))


def finalize():
    commit=source()
    for line in (EVIDENCE/'source.sha256').read_text().splitlines():
        digest, path=line.split('  ',1)
        assert sha(ROOT/path)==digest, 'Source changed during export: '+path
    info={}
    # Use the publication's real manifest and menu implementation, not a
    # synthetic capability claim or an alternative model scene.
    identity=exact_section('          bomber_source = Path(', '          landing_adapter = Path(')
    exec(identity,dict(Path=Path,re=re,hashlib=hashlib,info=info,os=os))
    assert info['a08_ventral_review']=='ventral-v1' and info['a08_wing_review']=='wing-v1'
    pck=OUT/'index.pck'
    assert pck.is_file()
    packed=pck.read_bytes()
    info.update(source_commit=commit,bundle_sha256=hashlib.sha256(packed).hexdigest())
    assert info['a08_rounded_profile']=='rounded-v1'
    assert info['a08_rounded_profile_source_sha256']==sha(ROOT/'scripts/ui/A08ForwardProfilePrototype.gd')
    assert info['a08_combined_sculpt']=='sculpt-v1'
    for stem,key in [('A08NoseSeamPrototype','a08_seam_source_sha256'),('A08ConformalFinPanelsPrototype','a08_fin_source_sha256'),('A08CombinedAirframeSculpt','a08_sculpt_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    assert info['a08_integral_airframe']=='integral-v1' and info['a08_seam_cache']=='exact-v1'
    for stem,key in [('A08FinPanelFinishPrototype','a08_fin_finish_source_sha256'),('A08MachinedAirframeReview','a08_machined_source_sha256'),('A08CanopyOpticalFinishPrototype','a08_optical_source_sha256'),('A08IntegralAirframeReview','a08_integral_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    assert info['a08_integral_dorsal']=='dorsal-integral-v1'
    for stem,key in [('A08DorsalSpineFinishPrototype','a08_spine_source_sha256'),('A08IntegralDorsalReview','a08_integral_dorsal_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    assert info['a08_integral_latches']=='latches-integral-v1'
    for stem,key in [('A08WingLatchGeometryPrototype','a08_latch_source_sha256'),('A08IntegralLatchesReview','a08_integral_latches_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    for keys,field in [(('a08_integral_identity_sha256','a08_spine_source_sha256','a08_integral_dorsal_source_sha256'),'a08_integral_dorsal_identity_sha256'),(('a08_integral_dorsal_identity_sha256','a08_latch_source_sha256','a08_integral_latches_source_sha256'),'a08_integral_latches_identity_sha256')]:
        assert info[field]==hashlib.sha256(''.join(info[key] for key in keys).encode('ascii')).hexdigest()
    assert info['a08_integral_coated']=='coated-integral-v1'
    for stem,key in [('A08WingPanelCoatingPrototype','a08_wing_coating_source_sha256'),('A08CoatedAirframeReview','a08_coated_airframe_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    keys=('a08_integral_latches_identity_sha256','a08_wing_coating_source_sha256','a08_coated_airframe_source_sha256')
    assert info['a08_integral_coated_identity_sha256']==hashlib.sha256(''.join(info[key] for key in keys).encode('ascii')).hexdigest()
    assert info['a08_release']=='1.11.0'
    prod_keys=('a08_integral_coated_identity_sha256','a08_production_source_sha256','a08_factory_source_sha256','a08_adapter_source_sha256')
    for stem,key in [('A08ProductionArt','a08_production_source_sha256'),('UnitModels3D','a08_factory_source_sha256'),('BastionStudioAdapter','a08_adapter_source_sha256')]:
        assert info[key]==sha(ROOT/('scripts/ui/'+stem+'.gd'))
    assert info['a08_production_identity_sha256']==hashlib.sha256(''.join(info[key] for key in prod_keys).encode('ascii')).hexdigest()
    receipt=inspect_pack(packed,True,(*SIX_MODE_EXTRA,'A08VentralServiceReview','A08VentralDetailStack','A08VentralReliefReview','A08AftVentralRailsReview','A08VentralSkinDetailReview','A08DorsalControlFairingsReview','A08ControlSurfaceSatinReview','A08ForwardProfilePrototype','A08NoseSeamPrototype','A08ConformalFinPanelsPrototype','A08CombinedAirframeSculpt','A08FinPanelFinishPrototype','A08MachinedAirframeReview','A08CanopyOpticalFinishPrototype','A08IntegralAirframeReview','A08DorsalSpineFinishPrototype','A08IntegralDorsalReview','A08WingLatchGeometryPrototype','A08IntegralLatchesReview','A08WingPanelCoatingPrototype','A08CoatedAirframeReview','A08ProductionArt','UnitModels3D'))
    assert len(receipt['resources'])==60
    (EVIDENCE/'pck.json').write_text(json.dumps(dict(source_commit=commit,bundle_sha256=info['bundle_sha256'],**receipt),indent=2)+'\n')
    (OUT/'studio-version.json').write_text(json.dumps(info,indent=2)+'\n')
    menu=exact_section('          a08_modes = [','          viewer.write_text(page.replace(')
    ctx=dict(info=info,html=html,re=re)
    exec(menu,ctx)
    viewer=OUT/'index.html'
    page=viewer.read_text()
    assert page.count('</body>')==1 and 'id="canvas"' in page
    badge='<nav aria-label="Navegacion TARVOKA Estudio 3D"><a href="?unidad=a08">Estudio</a></nav><div id="tarvoka-engineer-build">Revisión aislada · '+commit[:12]+' · <a href="?unidad=a08">A08</a> · <a href="studio-version.json">versión</a></div>'
    viewer.write_text(page.replace('</body>',badge+ctx['a08_menu']+ctx['a02_menu']+'\n</body>'))
    env=dict(EXPECTED_SOURCE=commit,EXPECTED_BUNDLE=info['bundle_sha256'],EXPECTED_A08_VENTRAL=info['a08_ventral_source_sha256'],EXPECTED_A08_PROFILE=info['a08_rounded_profile_source_sha256'],EXPECTED_A08_SEAM=info['a08_seam_source_sha256'],EXPECTED_A08_FIN=info['a08_fin_source_sha256'],EXPECTED_A08_SCULPT=info['a08_sculpt_source_sha256'],EXPECTED_A08_FIN_FINISH=info['a08_fin_finish_source_sha256'],EXPECTED_A08_MACHINED=info['a08_machined_source_sha256'],EXPECTED_A08_OPTICAL=info['a08_optical_source_sha256'],EXPECTED_A08_INTEGRAL=info['a08_integral_source_sha256'],EXPECTED_A08_SPINE=info['a08_spine_source_sha256'],EXPECTED_A08_INTEGRAL_DORSAL=info['a08_integral_dorsal_source_sha256'],EXPECTED_A08_LATCH=info['a08_latch_source_sha256'],EXPECTED_A08_INTEGRAL_LATCHES=info['a08_integral_latches_source_sha256'],EXPECTED_A08_LATCHES_IDENTITY=info['a08_integral_latches_identity_sha256'],EXPECTED_A08_COATED_IDENTITY=info['a08_integral_coated_identity_sha256'],EXPECTED_A08_WING_COATING=info['a08_wing_coating_source_sha256'],EXPECTED_A08_COATED_AIRFRAME=info['a08_coated_airframe_source_sha256'],EXPECTED_A08_RELEASE=info['a08_release'],EXPECTED_A08_PRODUCTION_IDENTITY=info['a08_production_identity_sha256'])
    with open(os.environ['GITHUB_ENV'],'a') as f:
        for k,v in env.items():f.write(k+'='+v+'\n')
    print('PASS A08 FOCAL EXPORT IDENTITY',json.dumps(info))


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('phase',choices=['prepare','finalize'])
    args=parser.parse_args()
    {'prepare':prepare,'finalize':finalize}[args.phase]()
