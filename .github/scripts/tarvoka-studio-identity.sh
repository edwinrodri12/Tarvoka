set -euo pipefail
sha256sum -c /tmp/tarvoka-engineer-source.sha256
if test -s /tmp/tarvoka-a04-overlay.sha256; then sha256sum -c /tmp/tarvoka-a04-overlay.sha256; fi
if test -s /tmp/tarvoka-a06-model.sha256; then sha256sum -c /tmp/tarvoka-a06-model.sha256; fi
if [ -s scripts/ui/A08BomberV1.gd ]; then
  sha256sum -c /tmp/tarvoka-a08-model.sha256
  sha256sum -c /tmp/tarvoka-a08-auditor.sha256
  if [ -f /tmp/tarvoka-a08-shared-source.sha256 ] || grep -Fq '_a08_production_requested' scripts/ui/BastionStudioAdapter.gd; then
    test -s /tmp/tarvoka-a08-shared-source.sha256
    test -s /tmp/tarvoka-a08-shared-assembled.sha256
    test "$(wc -l < /tmp/tarvoka-a08-shared-assembled.sha256)" -eq 2
    test "$(grep -Ec '^[a-f0-9]{64}  scripts/ui/UnitModels3D\.gd$' /tmp/tarvoka-a08-shared-assembled.sha256)" -eq 1
    test "$(grep -Ec '^[a-f0-9]{64}  scripts/ui/BastionStudioAdapter\.gd$' /tmp/tarvoka-a08-shared-assembled.sha256)" -eq 1
    sha256sum -c /tmp/tarvoka-a08-shared-assembled.sha256
  fi
fi
if grep -Fq 'res://scripts/ui/InfantryGroundContact.gd' scripts/ui/BattleTerrain3D.gd; then
  test -s /tmp/tarvoka-infantry-ground-contact.sha256
  sha256sum -c /tmp/tarvoka-infantry-ground-contact.sha256
fi
if test -s /tmp/tarvoka-patrol-actions.sha256; then
  sha256sum -c /tmp/tarvoka-patrol-actions.sha256
fi
grep -Fq 'InfantryEngineerV17.apply' scripts/ui/UnitModels3D.gd
source_sha="$(cat /tmp/tarvoka-studio-source-sha)"
[[ "$source_sha" =~ ^[0-9a-f]{40}$ ]]
export STUDIO_SOURCE_SHA="$source_sha"
if test -s /tmp/tarvoka-a03-overlay.json || grep -Fq 'A03PreviewArt' scripts/ui/BastionStudioAdapter.gd || test -e scripts/ui/A03LoiteringArtV1.gd; then
  test -s /tmp/tarvoka-a03-overlay.json
  python3 tools/stage_a03_studio_overlay.py verify --target . --commit "$source_sha" --receipt /tmp/tarvoka-a03-overlay.json
fi
python3 - <<'PY'
from pathlib import Path
import hashlib
import html
import json
import os
import re
root = Path('build/web')
source = Path('scripts/ui/InfantryEngineerOuterArmorV17.gd')
naval_source = Path('scripts/ui/UnitModels3D.gd')
patrol_versions = re.findall(r'root\.set_meta\("patrol_art_revision","([0-9]+\.[0-9]+)"\)', naval_source.read_text(encoding='utf-8'))
assert len(patrol_versions) == 1, 'Ambiguous M01 source revision'
patrol_revision = patrol_versions[0]
commit = os.environ['STUDIO_SOURCE_SHA']
rig = Path('scripts/ui/InfantryEngineerFinishV9.gd')
sculpt_text = source.read_text(encoding='utf-8')
rig_text = rig.read_text(encoding='utf-8')
adapter_text = Path('scripts/ui/BastionStudioAdapter.gd').read_text(encoding='utf-8')
v19 = ('model.set_meta(V9Hands.COMPACT_ARMS,true)' in sculpt_text and
       'tarvoka_engineer_compact_arms_v19' in rig_text)
v18 = ('model.set_meta(V9Hands.COMPACT_HANDS,true)' in sculpt_text and
       'tarvoka_engineer_compact_hands_v18' in rig_text)
revision = 'V19' if v19 else ('V18' if v18 else 'V17')
if revision != 'V17':
    assert 'engineer_art_revision' in adapter_text, 'Missing runtime engineer revision proof'
info = {
    'logistic_preview_revision': 'V94.5',
    'logistic_entry': '?unidad=logistico',
    'logistic_kit_sha256': hashlib.sha256(Path('scripts/ui/LogisticStudioPackReview.gd').read_bytes()).hexdigest(),
    'medic_preview_revision': 'V93',
    'medic_head_link': 1,
    'medic_art_source_commit': '310bed947d0b20b91951818fde4dd42991e74c9d',
    'sniper_art_source_commit': '0102a47546dab72246665d44c3a7bc64655f648b',
    'sniper_preview_revision': 'V97-review',
    'sniper_preview_sculpt_sha256': hashlib.sha256(Path('scripts/ui/SniperStudioSculptReview.gd').read_bytes()).hexdigest(),
    'sniper_preview_kit_sha256': hashlib.sha256(Path('scripts/ui/SniperStudioKitReview.gd').read_bytes()).hexdigest(),
    'medic_preview_sculpt_sha256': hashlib.sha256(Path('scripts/ui/MedicStudioSculptReview.gd').read_bytes()).hexdigest(),
    'medic_preview_kit_sha256': hashlib.sha256(Path('scripts/ui/MedicStudioKitReview.gd').read_bytes()).hexdigest(),
    'engineer': 'G05 ' + revision,
    'engineer_art_revision': revision,
    'engineer_base_edition': 'V17',
    'engineer_rig_sha256': hashlib.sha256(rig.read_bytes()).hexdigest(),
    'a02': 'V31 EN REVISION',
    'a02_source_sha256': hashlib.sha256(Path('scripts/ui/A02FpvArtV1.gd').read_bytes()).hexdigest(),
    'source_commit': commit,
    'destroyer': 'V1.36',
    'patrol': 'V' + patrol_revision,
    'patrol_status': 'EN REVISION',
    'patrol_entry': '?unidad=patrol',
    'patrol_source_sha256': hashlib.sha256(naval_source.read_bytes()).hexdigest(),
    'destroyer_source_sha256': hashlib.sha256(Path('scripts/ui/UnitModels3D.gd').read_bytes()).hexdigest(),
    'engineer_source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
    'bundle_sha256': hashlib.sha256((root / 'index.pck').read_bytes()).hexdigest(),
}
model_source = Path('scripts/ui/UnitModels3D.gd').read_bytes()
lod8_source = Path('scripts/ui/InfantryEngineerLod8AccessoryReview.gd')
if b'EngineerLod8Accessory.install(model)' in model_source:
    assert lod8_source.is_file(), 'Missing Engineer LOD8 helper'
    info['engineer_lod8_accessory_sha256'] = hashlib.sha256(lod8_source.read_bytes()).hexdigest()
fighter_revision = re.search(rb'const FIGHTER_CANDIDATE_REVISION: String\s*=\s*"([0-9.]+)"', model_source)
if b'fighter_fx_revision' in model_source:
    assert fighter_revision, 'A07 revision missing from native factory'
    info['a07'] = 'V' + fighter_revision.group(1).decode() + ' EN REVISION'
    info['a07_source_sha256'] = hashlib.sha256(model_source).hexdigest()
transport_source = Path('scripts/ui/A06TransportHelicopterV1.gd')
if transport_source.is_file() and b'A06Transport.build' in Path('scripts/ui/UnitModels3D.gd').read_bytes():
    assert b'A06PreviewArt' in Path('scripts/ui/BastionStudioAdapter.gd').read_bytes(), 'Missing A06 shared selector'
    info['a06'] = 'V1.2 EN REVISION'
    info['a06_source_sha256'] = hashlib.sha256(transport_source.read_bytes()).hexdigest()
    info['a06_factory_sha256'] = hashlib.sha256(model_source).hexdigest()
    transport_adapter = Path('scripts/ui/BastionStudioAdapter.gd').read_bytes()
    assert b'func _a06_entry_evidence()' in transport_adapter and b'V1.2 EN REVISI' in transport_adapter
    info['a06_adapter_sha256'] = hashlib.sha256(transport_adapter).hexdigest()
    info['a06_entry'] = '?unidad=a06'
# Attest A03 only when present in the actual assembled source and compiled pack.
if (any(Path('scripts/ui/' + stem + '.gd').exists() for stem in
        ('A03LoiteringArtV1', 'A03InspectionPlaybackV1', 'A03BattleActionsV1'))
        or b'A03Art' in model_source or 'A03PreviewArt' in adapter_text):
    import sys
    sys.path.insert(0, str(Path('tools').resolve()))
    from a03_distribution_contract import web_identity
    a03_info = web_identity(Path('.'), (root / 'index.pck').read_bytes(), assembled_studio=True)
    if not a03_info:
        raise ValueError('Missing A03 distribution identity')
    info.update(a03_info)
bomber_source = Path('scripts/ui/A08BomberV1.gd')
if bomber_source.is_file():
    bomber_revision = re.search(rb'const REVISION := "([0-9.]+)"', bomber_source.read_bytes())
    assert bomber_revision, 'Missing A08 revision'
    info['a08'] = 'V' + bomber_revision.group(1).decode() + ' EN REVISION'
    info['a08_source_sha256'] = hashlib.sha256(bomber_source.read_bytes()).hexdigest()
    if b'res://scripts/ui/A08InspectionFinishV110.gd' in bomber_source.read_bytes():
        finish_source = Path('scripts/ui/A08InspectionFinishV110.gd')
        assert finish_source.is_file() and finish_source.stat().st_size > 0, 'Missing A08 inspection finish source'
        info['a08_finish_source_sha256'] = hashlib.sha256(finish_source.read_bytes()).hexdigest()
        if b'const STRUCTURE_FLAG:String="a08_structural_panel_review"' in finish_source.read_bytes():
            adapter = Path('scripts/ui/BastionStudioAdapter.gd')
            assert adapter.is_file() and b'func _a08_review_key(' in adapter.read_bytes(), 'Missing optional A08 Studio integration'
            info['a08_optional_review'] = 'structural-v1'
            if b'const COCKPIT_FLAG:String="a08_cockpit_intake_review"' in finish_source.read_bytes():
                assert b'func _a08_set_review_mode(' in adapter.read_bytes() and b'revision-cabina' in adapter.read_bytes(), 'Missing optional cockpit Studio integration'
                info['a08_cockpit_review'] = 'conformal-v1'
    if b'res://scripts/ui/A08ExhaustInspectionReview.gd' in bomber_source.read_bytes():
        exhaust_source = Path('scripts/ui/A08ExhaustInspectionReview.gd')
        assert exhaust_source.is_file() and exhaust_source.stat().st_size > 0, 'Missing A08 exhaust dependency'
        info['a08_exhaust_source_sha256'] = hashlib.sha256(exhaust_source.read_bytes()).hexdigest()
        adapter = Path('scripts/ui/BastionStudioAdapter.gd')
        if adapter.is_file() and b'revision-motores' in adapter.read_bytes():
            assert b'const FLAG:String="a08_exhaust_conformal_review"' in exhaust_source.read_bytes() and b'_a08_exhaust_requested' in adapter.read_bytes(), 'Incomplete exhaust Studio integration'
            assert info.get('a08_cockpit_review') == 'conformal-v1', 'Missing predecessor cockpit review'
            info['a08_exhaust_review'] = 'conformal-v1'
    if b'res://scripts/ui/A08NeutralPanelFinishReview.gd' in bomber_source.read_bytes():
        neutral_source = Path('scripts/ui/A08NeutralPanelFinishReview.gd')
        assert neutral_source.is_file() and neutral_source.stat().st_size > 0, 'Missing A08 neutral panel dependency'
        assert b'const FLAG:String="a08_neutral_panel_finish_review"' in neutral_source.read_bytes(), 'Wrong A08 neutral panel source'
        info['a08_neutral_source_sha256'] = hashlib.sha256(neutral_source.read_bytes()).hexdigest()
        neutral_adapter = Path('scripts/ui/BastionStudioAdapter.gd')
        if neutral_adapter.is_file() and b'revision-paneles' in neutral_adapter.read_bytes():
            assert b'_a08_neutral_requested' in neutral_adapter.read_bytes() and b'A08NeutralReview.FLAG' in neutral_adapter.read_bytes(), 'Incomplete A08 neutral Studio integration'
            assert info.get('a08_exhaust_review') == 'conformal-v1', 'Missing exhaust predecessor for neutral panels'
            info['a08_neutral_review'] = 'neutral-v1'
    wing_paths = [["scripts/ui/A08SeatedWingJoinReview.gd","a08_wing_seated_source_sha256","a08_seated_wing_join_review"],["scripts/ui/A08WingJoinFinishReview.gd","a08_wing_source_sha256","a08_wing_join_detail_review"]]
    wing_refs = [b'res://'+path.encode() in bomber_source.read_bytes() for path,_,_ in wing_paths]
    wing_adapter_path = Path('scripts/ui/BastionStudioAdapter.gd')
    wing_adapter = wing_adapter_path.read_bytes() if wing_adapter_path.is_file() else b''
    wing_requested = b'revision-alas' in wing_adapter
    if any(wing_refs) or wing_requested:
        assert all(wing_refs), 'Incomplete A08 wing model dependencies'
        for path,key,flag in wing_paths:
            dep = Path(path)
            assert dep.is_file() and dep.stat().st_size > 0, 'Missing A08 wing dependency: '+path
            assert ('const FLAG:String="'+flag+'"').encode() in dep.read_bytes(), 'Wrong A08 wing source: '+path
            info[key] = hashlib.sha256(dep.read_bytes()).hexdigest()
        if wing_requested:
            assert all(marker in wing_adapter for marker in (b'_a08_wing_requested',b'A08WingReview.FLAG',b'A08SeatedWingReview.FLAG')), 'Incomplete A08 wing Studio integration'
            assert info.get('a08_neutral_review') == 'neutral-v1', 'Missing neutral predecessor for A08 wings'
            info['a08_wing_review'] = 'wing-v1'
    if b'revision-ventral' in wing_adapter:
        assert info.get('a08_wing_review') == 'wing-v1', 'Missing wing predecessor for A08 ventral'
        assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08VentralServiceReview.gd',b'_a08_ventral_requested',b'A08VentralReview.FLAG',b'_a08_ventral_fitting_evidence')), 'Incomplete A08 ventral Studio integration'
        assert b'A08VentralReview.apply' in wing_adapter or b'A08VentralStack.set_level' in wing_adapter, 'Incomplete A08 ventral Studio integration'
        ventral_source = Path('scripts/ui/A08VentralServiceReview.gd')
        assert ventral_source.is_file() and ventral_source.stat().st_size > 0, 'Missing A08 ventral dependency'
        assert b'const FLAG:String="a08_ventral_service_review"' in ventral_source.read_bytes(), 'Wrong A08 ventral source'
        info['a08_ventral_source_sha256'] = hashlib.sha256(ventral_source.read_bytes()).hexdigest()
        info['a08_ventral_review'] = 'ventral-v1'
    if b'revision-rejillas' in wing_adapter or b'revision-refuerzos' in wing_adapter:
        assert info.get('a08_ventral_review')=='ventral-v1', 'Missing ventral predecessor for A08 stack'
        assert all(marker in wing_adapter for marker in (b'revision-rejillas',b'revision-refuerzos',b'A08VentralStack.set_level',b'_a08_ventral_level_requested',b'_a08_stack_evidence',b'A08ReliefReview.parts',b'A08AftReview.parts')), 'Incomplete A08 dorsal/ventral stack Studio'
        for name,key,marker in [
            ('A08VentralDetailStack','a08_ventral_stack_source_sha256',('const MAX_LEVEL:int=6' if b'revision-satinado' in wing_adapter else ('const MAX_LEVEL:int=5' if b'revision-dorsal' in wing_adapter else ('const MAX_LEVEL:int=4' if b'revision-piel' in wing_adapter else 'const MAX_LEVEL:int=3')))),
            ('A08VentralReliefReview','a08_relief_source_sha256','const FLAG:String="a08_ventral_relief_review"'),
            ('A08AftVentralRailsReview','a08_aft_source_sha256','const FLAG:String="a08_aft_rails_review"')]:
            dep=Path('scripts/ui/'+name+'.gd')
            assert dep.is_file() and dep.stat().st_size>0, 'Missing A08 stack dependency '+name
            assert marker.encode() in dep.read_bytes(), 'Wrong A08 stack dependency '+name
            assert ('res://scripts/ui/'+name+'.gd').encode() in wing_adapter, 'Missing A08 stack preload '+name
            info[key]=hashlib.sha256(dep.read_bytes()).hexdigest()
        info['a08_relief_review']='relief-v1'
        info['a08_aft_review']='aft-v1'
        if b'revision-piel' in wing_adapter:
            skin=Path('scripts/ui/A08VentralSkinDetailReview.gd')
            assert skin.is_file() and b'const FLAG:String="a08_ventral_skin_review"' in skin.read_bytes(), 'Wrong A08 skin dependency'
            assert b'res://scripts/ui/A08VentralSkinDetailReview.gd' in wing_adapter, 'Missing A08 skin preload'
            info['a08_skin_source_sha256']=hashlib.sha256(skin.read_bytes()).hexdigest()
            info['a08_skin_review']='skin-v1'
            if b'revision-dorsal' in wing_adapter:
                dorsal=Path('scripts/ui/A08DorsalControlFairingsReview.gd')
                assert dorsal.is_file() and b'const FLAG:String="a08_dorsal_control_fairings_review"' in dorsal.read_bytes(), 'Wrong A08 dorsal dependency'
                assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08DorsalControlFairingsReview.gd',b'A08DorsalReview.parts',b'"dorsal_visible"',b'requested_view=="superior"')), 'Incomplete A08 dorsal Studio'
                info['a08_dorsal_source_sha256']=hashlib.sha256(dorsal.read_bytes()).hexdigest()
                info['a08_dorsal_review']='dorsal-v1'
                if b'revision-satinado' in wing_adapter:
                    satin=Path('scripts/ui/A08ControlSurfaceSatinReview.gd')
                    assert satin.is_file() and b'const FLAG:String="a08_control_surface_satin_review"' in satin.read_bytes(), 'Wrong A08 satin dependency'
                    assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08ControlSurfaceSatinReview.gd',b'A08SatinReview.parts',b'"satin_visible"')), 'Incomplete A08 satin Studio'
                    info['a08_satin_source_sha256']=hashlib.sha256(satin.read_bytes()).hexdigest()
                    info['a08_satin_review']='satin-v1'
                    if b'_a08_profile_requested' in wing_adapter:
                        profile=Path('scripts/ui/A08ForwardProfilePrototype.gd')
                        assert profile.is_file() and b'a08_forward_profile_prototype_bank' in profile.read_bytes(), 'Missing certified A08 rounded profile'
                        assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08ForwardProfilePrototype.gd',b'_a08_profile_key',b'A08RoundedProfile.apply',b'"rounded_profile"')), 'Incomplete optional A08 profile integration'
                        info['a08_rounded_profile']='rounded-v1'
                        info['a08_rounded_profile_source_sha256']=hashlib.sha256(profile.read_bytes()).hexdigest()
                        if b'_a08_integral_requested' in wing_adapter:
                            assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08IntegralAirframeReview.gd',b'A08IntegralAirframe.apply',b'"integral_airframe"',b'A08CombinedSculpt.apply')), 'Incomplete A08 integral integration'
                            keys=[]
                            for stem,key,marker in [('A08NoseSeamPrototype','a08_seam_source_sha256',b'a08_nose_seam_prototype_bank'),('A08ConformalFinPanelsPrototype','a08_fin_source_sha256',b'a08_conformal_fin_panel_bank'),('A08CombinedAirframeSculpt','a08_sculpt_source_sha256',b'a08_combined_airframe_sculpt'),('A08FinPanelFinishPrototype','a08_fin_finish_source_sha256',b'a08_fin_panel_finish_bank'),('A08MachinedAirframeReview','a08_machined_source_sha256',b'a08_machined_airframe_bank'),('A08CanopyOpticalFinishPrototype','a08_optical_source_sha256',b'a08_canopy_optical_finish_bank'),('A08IntegralAirframeReview','a08_integral_source_sha256',b'a08_integral_airframe_bank')]:
                                part=Path('scripts/ui/'+stem+'.gd')
                                assert part.is_file() and marker in part.read_bytes(), 'Missing A08 integral dependency '+stem
                                info[key]=hashlib.sha256(part.read_bytes()).hexdigest()
                                keys.append(key)
                            seam=Path('scripts/ui/A08NoseSeamPrototype.gd')
                            assert all(marker in seam.read_bytes() for marker in (b'MAX_GEOMETRY_CACHE',b'_mesh_payload',b'_radial_builds')), 'Missing validated bounded seam cache'
                            info['a08_combined_sculpt']='sculpt-v1'
                            info['a08_integral_airframe']='integral-v1'
                            info['a08_seam_cache']='exact-v1'
                            info['a08_integral_identity_sha256']=hashlib.sha256(''.join(info[key] for key in keys).encode('ascii')).hexdigest()
                            if b'_a08_integral_dorsal_requested' in wing_adapter:
                                assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08IntegralDorsalReview.gd',b'A08IntegralDorsal.apply',b'"integral_dorsal"')), 'Incomplete A08 integral dorsal integration'
                                dorsal_keys=[]
                                for stem,key,marker in [('A08DorsalSpineFinishPrototype','a08_spine_source_sha256',b'a08_spine_finish_bank'),('A08IntegralDorsalReview','a08_integral_dorsal_source_sha256',b'a08_integral_dorsal_bank')]:
                                    part=Path('scripts/ui/'+stem+'.gd')
                                    assert part.is_file() and marker in part.read_bytes(), 'Missing A08 dorsal dependency '+stem
                                    info[key]=hashlib.sha256(part.read_bytes()).hexdigest()
                                    dorsal_keys.append(key)
                                info['a08_integral_dorsal']='dorsal-integral-v1'
                                info['a08_integral_dorsal_identity_sha256']=hashlib.sha256((info['a08_integral_identity_sha256']+''.join(info[key] for key in dorsal_keys)).encode('ascii')).hexdigest()
                                if b'_a08_integral_latches_requested' in wing_adapter:
                                    assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08IntegralLatchesReview.gd',b'A08IntegralLatches.apply',b'"integral_latches"')), 'Incomplete A08 integral latch integration'
                                    latch_keys=[]
                                    for stem,key,marker in [('A08WingLatchGeometryPrototype','a08_latch_source_sha256',b'a08_wing_latch_geometry_bank'),('A08IntegralLatchesReview','a08_integral_latches_source_sha256',b'a08_integral_latches_bank')]:
                                        part=Path('scripts/ui/'+stem+'.gd')
                                        assert part.is_file() and marker in part.read_bytes(), 'Missing A08 latch dependency '+stem
                                        info[key]=hashlib.sha256(part.read_bytes()).hexdigest()
                                        latch_keys.append(key)
                                    info['a08_integral_latches']='latches-integral-v1'
                                    info['a08_integral_latches_identity_sha256']=hashlib.sha256((info['a08_integral_dorsal_identity_sha256']+''.join(info[key] for key in latch_keys)).encode('ascii')).hexdigest()
                                    if b'_a08_coated_requested' in wing_adapter:
                                        assert os.environ.get('TARVOKA_A08_COATED_FOCAL_REVIEW')=='1' or b'_a08_production_requested' in wing_adapter, 'A08 coated mode remains isolated until its shared replay gate is certified'
                                        assert all(marker in wing_adapter for marker in (b'res://scripts/ui/A08CoatedAirframeReview.gd',b'A08CoatedAirframe.apply',b'"integral_coated"')), 'Incomplete A08 coated integration'
                                        coat_keys=[]
                                        for stem,key,marker in [('A08WingPanelCoatingPrototype','a08_wing_coating_source_sha256',b'a08_wing_panel_coating_bank'),('A08CoatedAirframeReview','a08_coated_airframe_source_sha256',b'a08_coated_airframe_bank')]:
                                            part=Path('scripts/ui/'+stem+'.gd')
                                            assert part.is_file() and marker in part.read_bytes(), 'Missing A08 coating dependency '+stem
                                            info[key]=hashlib.sha256(part.read_bytes()).hexdigest()
                                            coat_keys.append(key)
                                        info['a08_integral_coated']='coated-integral-v1'
                                        info['a08_integral_coated_identity_sha256']=hashlib.sha256((info['a08_integral_latches_identity_sha256']+''.join(info[key] for key in coat_keys)).encode('ascii')).hexdigest()
                                        if b'_a08_production_requested' in wing_adapter:
                                            production=Path('scripts/ui/A08ProductionArt.gd')
                                            factory=Path('scripts/ui/UnitModels3D.gd')
                                            assert production.is_file() and factory.is_file()
                                            assert all(marker in production.read_bytes() for marker in (b'RELEASE:String="1.11.0"',b'Coated.apply(actor)',b'a08_production_version',b'if detail<13:return Art.build(faction,detail)')), 'Invalid A08 production facade'
                                            assert b'A08Production.build(faction,art_level)' in factory.read_bytes() and all(marker in wing_adapter for marker in (b'A08Production.valid',b'A08Production.evidence',b'_a08_production_requested:bool=true')), 'Incomplete A08 production wiring'
                                            info['a08_release']='1.11.0'
                                            info['a08_production_source_sha256']=hashlib.sha256(production.read_bytes()).hexdigest()
                                            info['a08_factory_source_sha256']=hashlib.sha256(factory.read_bytes()).hexdigest()
                                            info['a08_adapter_source_sha256']=hashlib.sha256(wing_adapter).hexdigest()
                                            info['a08_production_identity_sha256']=hashlib.sha256((info['a08_integral_coated_identity_sha256']+info['a08_production_source_sha256']+info['a08_factory_source_sha256']+info['a08_adapter_source_sha256']).encode('ascii')).hexdigest()
required_nine = Path('/tmp/tarvoka-a08-required-nine')
if required_nine.is_file():
    assert info.get('a08_relief_review') == required_nine.read_text().strip(), 'Required A08 nine review lost during export'
required_ten = Path('/tmp/tarvoka-a08-required-ten')
if required_ten.is_file():
    assert info.get('a08_skin_review') == required_ten.read_text().strip(), 'Required A08 ten review lost during export'
required_eleven = Path('/tmp/tarvoka-a08-required-eleven')
if required_eleven.is_file():
    assert info.get('a08_dorsal_review') == required_eleven.read_text().strip(), 'Required A08 eleven review lost during export'
required_twelve = Path('/tmp/tarvoka-a08-required-twelve')
if required_twelve.is_file():
    assert info.get('a08_satin_review') == required_twelve.read_text().strip(), 'Required A08 twelve review lost during export'
required_profile = Path('/tmp/tarvoka-a08-required-profile')
if required_profile.is_file():
    assert info.get('a08_rounded_profile') == required_profile.read_text().strip(), 'Required A08 rounded profile lost during export'
required_integral = Path('/tmp/tarvoka-a08-required-integral')
if required_integral.is_file():
    assert info.get('a08_integral_airframe')==required_integral.read_text().strip(), 'Required A08 integral review lost during export'
    assert info.get('a08_seam_cache')=='exact-v1' and re.fullmatch('[a-f0-9]{64}',info.get('a08_integral_identity_sha256',''))
for suffix,key,identity in [('dorsal','a08_integral_dorsal','a08_integral_dorsal_identity_sha256'),('latches','a08_integral_latches','a08_integral_latches_identity_sha256')]:
    required=Path('/tmp/tarvoka-a08-required-integral-'+suffix)
    if required.is_file():
        assert info.get(key)==required.read_text().strip(), 'Required A08 seven-layer review lost: '+suffix
        assert re.fullmatch('[a-f0-9]{64}',info.get(identity,'')), 'Invalid required A08 chained identity: '+suffix
required_ventral = Path('/tmp/tarvoka-a08-required-ventral-review')
if required_ventral.is_file():
    assert info.get('a08_ventral_review') == required_ventral.read_text().strip(), 'Required A08 ventral review lost during export'
required_neutral = Path('/tmp/tarvoka-a08-required-neutral-review')
if required_neutral.is_file():
    assert info.get('a08_neutral_review') == required_neutral.read_text().strip(), 'Required A08 neutral review lost during export'
required_wing = Path('/tmp/tarvoka-a08-required-wing-review')
if required_wing.is_file():
    assert info.get('a08_wing_review') == required_wing.read_text().strip(), 'Required A08 wing review lost during export'
required_exhaust = Path('/tmp/tarvoka-a08-required-exhaust-review')
if required_exhaust.is_file():
    assert info.get('a08_exhaust_review') == required_exhaust.read_text().strip(), 'Required A08 exhaust capability lost during export'
macro_adapter_path = Path('scripts/ui/BastionStudioAdapter.gd')
macro_adapter = macro_adapter_path.read_bytes() if macro_adapter_path.is_file() else b''
if b'func _a08_engine_bounds()' in macro_adapter:
    assert info.get('a08_exhaust_review') == 'conformal-v1', 'Missing exhaust predecessor for macro camera'
    assert b'var a08_view:Variant=' in macro_adapter and b'_a08_look("engines")' in macro_adapter and b'result["focus"]="engines"' in macro_adapter, 'Incomplete A08 macro camera'
    info['a08_engine_macro'] = 'rear-pair-v1'
required_macro = Path('/tmp/tarvoka-a08-required-engine-macro')
if required_macro.is_file():
    assert info.get('a08_engine_macro') == required_macro.read_text().strip(), 'Required A08 engine macro lost during export'
landing_adapter = Path('scripts/ui/CampUnifiedStudioAdapterV1.gd').read_text(encoding='utf-8')
if 'res://scripts/ui/M07LandingShipV1.gd' in landing_adapter:
    landing_art = Path('scripts/ui/M07LandingShipV1.gd').read_bytes()
    landing_controls = Path('scripts/ui/M07StudioControlsV1.gd').read_bytes()
    landing_versions = re.findall(rb'root\.set_meta\("m07_art_revision","([0-9]+\.[0-9]+)"\)', landing_art)
    assert len(landing_versions) == 1, 'Ambiguous native M07 source revision'
    info['m07'] = 'V' + landing_versions[0].decode()
    info['m07_entry'] = '?unidad=m07'
    info['m07_status'] = 'EN REVISION'
    info['m07_source_sha256'] = hashlib.sha256(landing_art).hexdigest()
    info['m07_controls_sha256'] = hashlib.sha256(landing_controls).hexdigest()
m07_profile_file = Path('/tmp/tarvoka-m07-v16-profile')
if m07_profile_file.is_file():
    import runpy
    m07_review = runpy.run_path('/tmp/tarvoka-m07-v16-package.py')
    expected = m07_review['identity'](Path('.'))
    assert expected == json.loads(Path('/tmp/tarvoka-m07-v16-source-identity.json').read_text()), 'M07 assembly sources changed after preflight'
    assert m07_profile_file.read_text().strip() == '1.6-weather-glass'
    expected['m07_inspection_profile'] = '1.6-weather-glass'
    info.update(expected)
    pack = (root / 'index.pck').read_bytes()
    m07_review['verify_candidate'](pack, info, expected, commit)
else:
    assert 'res://scripts/ui/M07InspectionFinishV16.gd' not in landing_adapter, 'Unattested M07 V1.6 host'
if 'res://scripts/ui/M03CorvetteV1.gd' in landing_adapter:
    corvette_art = Path('scripts/ui/M03CorvetteV1.gd').read_bytes()
    corvette_controls = Path('scripts/ui/M03StudioControlsV1.gd').read_bytes()
    corvette_frame = Path('scripts/ui/M03StudioFrameV1.gd').read_bytes()
    corvette_versions = re.findall(rb'root\.set_meta\("m03_art_revision","([0-9]+\.[0-9]+)"\)', corvette_art)
    assert len(corvette_versions) == 1, 'Ambiguous native M03 source revision'
    info['m03'] = 'V' + corvette_versions[0].decode()
    info['m03_entry'] = '?unidad=m03'
    info['m03_status'] = 'EN REVISION'
    info['m03_source_sha256'] = hashlib.sha256(corvette_art).hexdigest()
    info['m03_controls_sha256'] = hashlib.sha256(corvette_controls).hexdigest()
    info['m03_frame_sha256'] = hashlib.sha256(corvette_frame).hexdigest()
m08_receipt = Path('/tmp/tarvoka-m08-composed/m08-assembly-receipt.json')
if m08_receipt.is_file():
    m08 = json.loads(m08_receipt.read_text())
    assert m08['source_commit'] == commit, 'M08 checkout differs'
    assert m08['m08_revision'] == 'V1.7' and m08['m08_tactical_revision'] == 'V1.3'
    assert m08['m08_entry'] == '?unidad=m08'
    assert m08['m07_inspection_sources_sha256'] == info['m07_inspection_sources_sha256'], 'M07 composed identity differs'
    for name,digest in m08['m08_sources_sha256'].items():
        assert hashlib.sha256(Path(name).read_bytes()).hexdigest() == digest, 'M08 assembled source changed: ' + name
    for key in ('m08_revision','m08_tactical_revision','m08_entry','m08_sources_sha256'):
        info[key] = m08[key]
    info['m08_status'] = 'EN REVISION'
    if 'm04_revision' in m08:
        exec(Path('/tmp/tarvoka-m04-manifest.py').read_text())
    else:
        assert 'res://scripts/ui/M04StudioControlsV1.gd' not in landing_adapter, 'Unattested M04 host'
else:
    assert 'res://scripts/ui/M08StudioControlsV1.gd' not in landing_adapter, 'Unattested M08 host'
    assert 'res://scripts/ui/M04StudioControlsV1.gd' not in landing_adapter, 'Unattested M04 host'
canteen = Path('scripts/ui/LogisticStudioCanteenReview.gd')
if canteen.is_file():
    assert 'LogisticStudioCanteenReview.gd' in adapter_text
    info['logistic_v95_revision'] = 'V95-review'
    info['logistic_v95_entry'] = '?unidad=logistico&arte=v95'
    info['logistic_v95_kit_sha256'] = hashlib.sha256(canteen.read_bytes()).hexdigest()
guard_receipt = Path('/tmp/tarvoka-guard-provenance.json')
if guard_receipt.is_file():
    import subprocess
    guard_proof = json.loads(subprocess.check_output([
        'python3', '/tmp/tarvoka-guard-provenance.py', 'verify',
        '--target', '.', '--commit', commit, '--receipt', str(guard_receipt)
    ], text=True))
    info.update(guard_proof)
    if "func _guard_framing_evidence()" in adapter_text:
        navigation = Path("/tmp/tarvoka-guard-navigation.py")
        assert navigation.is_file() and 'id="tarvoka-guard-navigation"' in (root / "index.html").read_text(encoding="utf-8")
        info["guard_navigation_sha256"] = hashlib.sha256(navigation.read_bytes()).hexdigest()
        guard_page_html = (root / "index.html").read_text(encoding="utf-8")
        if 'data-guard-nav-version="3"' in guard_page_html:
            info["guard_navigation_version"] = 3
        elif 'data-guard-nav-version="2"' in guard_page_html:
            info["guard_navigation_version"] = 2
        raster_audit = Path("/tmp/tarvoka-guard-raster-audit.py")
        assert raster_audit.is_file()
        info["guard_raster_audit_sha256"] = hashlib.sha256(raster_audit.read_bytes()).hexdigest()
    pointer_audit = Path("/tmp/tarvoka-guard-pointer-audit.py")
    if pointer_audit.is_file():
        pointer_replay = Path("/tmp/tarvoka-guard-lower-face-webgl.cjs")
        assert pointer_replay.is_file() and 'guard_jaw_sha256' in info and 'guard_lower_mask_sha256' in info
        info["guard_pointer_audit_sha256"] = hashlib.sha256(pointer_audit.read_bytes()).hexdigest()
        info["guard_pointer_replay_sha256"] = hashlib.sha256(pointer_replay.read_bytes()).hexdigest()
else:
    assert 'func _guard_entry_evidence()' not in adapter_text, 'Missing required Guard provenance receipt'
m02_source = Path('scripts/ui/M02MissileBoatV1.gd')
if m02_source.is_file() and 'res://scripts/ui/M02MissileBoatV1.gd' in Path('scripts/ui/UnitModels3D.gd').read_text():
    m02_revision = re.search(r'const REVISION: String = "([0-9.]+)"', m02_source.read_text())
    assert m02_revision and 'func _m02_web_snapshot()' in Path('scripts/ui/BastionStudioAdapter.gd').read_text()
    recorded = Path('/tmp/tarvoka-m02-browser/source.sha256').read_text().splitlines()
    assert len(recorded) == 2
    assert recorded[0].split()[0] == hashlib.sha256(m02_source.read_bytes()).hexdigest()
    assert recorded[1].split()[0] == hashlib.sha256(Path('scripts/ui/M02BattleActionsV1.gd').read_bytes()).hexdigest()
    info['m02_revision'] = m02_revision.group(1)
    info['m02_entry'] = '?unidad=m02'
    info['m02_source_sha256'] = hashlib.sha256(m02_source.read_bytes()).hexdigest()
m06_source = Path('scripts/ui/M06SubmarineV1.gd')
if m06_source.is_file() and 'res://scripts/ui/M06SubmarineV1.gd' in Path('scripts/ui/UnitModels3D.gd').read_text():
    m06_revision = re.search(r'const REVISION: String = "([0-9.]+)"', m06_source.read_text())
    assert m06_revision and 'func _m06_web_snapshot()' in Path('scripts/ui/BastionStudioAdapter.gd').read_text()
    recorded = Path('/tmp/tarvoka-m06-browser/source.sha256').read_text().splitlines()
    combat_source=Path('scripts/ui/M06BattleActionsV1.gd')
    if 'res://scripts/ui/M06BattleActionsV1.gd' in Path('scripts/ui/BattleTerrain3D.gd').read_text():
        assert len(recorded) == 2 and combat_source.is_file()
        combat_digest=hashlib.sha256(combat_source.read_bytes()).hexdigest()
        assert recorded[1].split()[0] == combat_digest
        info['m06_combat_source_sha256'] = combat_digest
    else:
        assert len(recorded) == 1
    assert recorded[0].split()[0] == hashlib.sha256(m06_source.read_bytes()).hexdigest()
    info['m06_revision'] = m06_revision.group(1)
    info['m06_entry'] = '?unidad=m06'
    info['m06_source_sha256'] = hashlib.sha256(m06_source.read_bytes()).hexdigest()
# Weather is copied from the same source checkout into a historical host.
# Fail closed on a missing, duplicate, unknown or changed source entry.
weather_receipt = Path('/tmp/tarvoka-weather-v21-source.sha256')
weather_targets = {'scripts/ui/WeatherBiomeStudioAdapter.gd','scripts/ui/BattleWeather3D.gd','scripts/core/Weather.gd','tests/test_weather_biome_studio.gd'}
if weather_receipt.exists() or Path('scripts/ui/WeatherBiomeStudioAdapter.gd').exists():
    assert weather_receipt.is_file(), 'Missing weather source receipt'
    weather_files = {}
    for line in weather_receipt.read_text(encoding='utf-8').splitlines():
        match = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
        assert match, 'Malformed weather source receipt'
        digest, name = match.groups()
        assert name in weather_targets and name not in weather_files, 'Unexpected or repeated weather source'
        assert hashlib.sha256(Path(name).read_bytes()).hexdigest() == digest, 'Weather source changed: ' + name
        weather_files[name] = digest
    assert set(weather_files) == weather_targets, 'Incomplete weather source receipt'
    info['weather_v21_files_sha256'] = weather_files
    info['weather_v21_identity_sha256'] = hashlib.sha256(json.dumps(weather_files,sort_keys=True,separators=(',',':')).encode()).hexdigest()
(root / 'studio-version.json').write_text(json.dumps(info, indent=2) + '\n', encoding='utf-8')
viewer = root / 'index.html'
page = viewer.read_text(encoding='utf-8')
assert page.count('</body>') == 1
badge = (
    '<div id="tarvoka-engineer-build" role="status" '
    'style="position:fixed;right:8px;bottom:8px;z-index:950;'
    'padding:4px 7px;background:#14202acc;color:#ffe3a5;'
    'font:600 11px system-ui,Arial,sans-serif">'
    'Estudio · ' + html.escape(info['engineer']) + ' incluido · ' + html.escape(commit[:12])
    + ' · <a style="color:inherit" href="?unidad=a02" aria-label="Revisar A02 FPV en el mismo visor">A02 FPV</a>'
    + ' · <a style="color:inherit" href="?unidad=destroyer" aria-label="Revisar destructor naval en el mismo visor">Destructor</a>'
    + ' · <a style="color:inherit" href="?unidad=patrol" aria-label="Revisar patrullero naval en el mismo visor">M01 Patrullero V' + html.escape(patrol_revision) + '</a>'
    + (' · <a style="color:inherit" href="?unidad=m07" aria-label="Revisar M07 buque de desembarco en el mismo visor">M07 Desembarco ' + html.escape(info.get('m07_inspection_revision', info['m07'])) + '</a>' if 'm07' in info else '')
    + (' · <a style="color:inherit" href="?unidad=m08" aria-label="Revisar M08 dron naval en el mismo visor">M08 Dron naval ' + html.escape(info['m08_revision']) + '</a>' if 'm08_revision' in info else '')
    + (' · <a style="color:inherit" href="?unidad=m04" aria-label="Revisar fragata naval en el mismo visor">M04 Fragata V1.3</a>' if 'm04_revision' in info else '')
    + (' · <a style="color:inherit" href="?unidad=m02" aria-label="Revisar M02 lancha misilera en el mismo visor">M02 Lancha V' + html.escape(info['m02_revision']) + '</a>' if 'm02_revision' in info else '')
    + (' · <a style="color:inherit" href="?unidad=m06" aria-label="Revisar M06 submarino en el mismo visor">M06 Submarino V' + html.escape(info['m06_revision']) + '</a>' if 'm06_revision' in info else '')
    + (' · <a style="color:inherit" href="?unidad=m03" aria-label="Revisar M03 corbeta en el mismo visor">M03 Corbeta ' + html.escape(info['m03']) + '</a>' if 'm03' in info else '')
    + (' · <a style="color:inherit" href="?unidad=a03" aria-label="Revisar A03 en el mismo visor">A03 ' + html.escape(info['a03']) + '</a>' if 'a03' in info else '')
    + (' · <a style="color:inherit" href="?unidad=a06" aria-label="Revisar A06 transporte en el mismo visor">A06 Transporte ' + html.escape(info['a06']) + '</a>' if 'a06' in info else '')
    + (' · <a style="color:inherit" href="?unidad=a07" aria-label="Revisar A07 en el mismo visor">A07 ' + html.escape(info['a07']) + '</a>' if 'a07' in info else '')
    + (' · <a style="color:inherit" href="?unidad=a08" aria-label="Revisar A08 en el mismo visor">A08 ' + html.escape(info['a08']) + '</a>' if 'a08' in info else '')
    + ' · <a style="color:inherit" href="?unidad=medico" aria-label="Revisar médico V93 en el mismo visor">Médico V93</a>'
    + ' · <a style="color:inherit" href="?unidad=medico&amp;vista=casco" aria-label="Acercamiento de la cabeza del médico">Casco médico</a>'
    + ' · <a style="color:inherit" href="?unidad=logistico" aria-label="Revisar logístico a pie en el mismo visor">Logístico V94.5</a>'
    + (' · <a style="color:inherit" href="?unidad=logistico&amp;arte=v95" aria-label="Comparar candidato logístico V95 en el mismo visor">Logístico V95 · revisión</a>' if 'logistic_v95_revision' in info else '')
    + ' · <a style="color:inherit" href="?unidad=francotirador" aria-label="Revisar francotirador V97 en el mismo visor">Francotirador V97 · revisión</a>'
    + ' · <a style="color:inherit" href="studio-version.json">versión</a></div>'
)
# On A02 and destroyer inspection URLs the floating navigation obscures
# the native model, especially on landscape phones. Preserve every
# destination in a collapsed native HTML details menu, only here.
# A08 mode links are generated from the certified build capabilities.
# They stay hidden until the existing compact menu is available on A08.
a08_modes = [
    ('', 'Estándar', 'a08'),
    ('revision-estructural', 'Estructural · revisión', 'a08_optional_review'),
    ('revision-cabina', 'Cabina · revisión', 'a08_cockpit_review'),
    ('revision-motores', 'Motores · revisión', 'a08_exhaust_review'),
    ('revision-paneles', 'Paneles · revisión', 'a08_neutral_review'),
    ('revision-alas', 'Alas · revisión', 'a08_wing_review'),
    ('revision-ventral', 'Vientre · revisión', 'a08_ventral_review'),
    ('revision-rejillas', 'Rejillas · revisión', 'a08_relief_review'),
    ('revision-refuerzos', 'Refuerzos · revisión', 'a08_aft_review'),
    ('revision-piel', 'Piel · revisión', 'a08_skin_review'),
    ('revision-dorsal', 'Actuadores · revisión', 'a08_dorsal_review'),
    ('revision-satinado', 'Mandos satinados · revisión', 'a08_satin_review'),
]
import hashlib
a08_menu = ''
production_menu = info.get('a08_release')=='1.11.0' and all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in ('a08_integral_coated_identity_sha256','a08_production_source_sha256','a08_factory_source_sha256','a08_adapter_source_sha256')) and hashlib.sha256(''.join(info[key] for key in ('a08_integral_coated_identity_sha256','a08_production_source_sha256','a08_factory_source_sha256','a08_adapter_source_sha256')).encode('ascii')).hexdigest()==info.get('a08_production_identity_sha256')
if info.get('a08_optional_review') == 'structural-v1':
    links = []
    for mode, label, capability in a08_modes:
        expected_mode = {'revision-estructural':'structural-v1','revision-paneles':'neutral-v1','revision-alas':'wing-v1','revision-ventral':'ventral-v1','revision-rejillas':'relief-v1','revision-refuerzos':'aft-v1','revision-piel':'skin-v1','revision-dorsal':'dorsal-v1','revision-satinado':'satin-v1'}.get(mode,'conformal-v1')
        if mode and info.get(capability) != expected_mode:
            continue
        if mode == 'revision-ventral' and (info.get('a08_wing_review') != 'wing-v1' or not re.fullmatch('[a-f0-9]{64}',info.get('a08_ventral_source_sha256',''))):
            continue
        if mode in ('revision-rejillas','revision-refuerzos','revision-piel','revision-dorsal','revision-satinado'):
            if info.get('a08_ventral_review')!='ventral-v1' or info.get('a08_wing_review')!='wing-v1' or info.get('a08_relief_review')!='relief-v1':
                continue
            keys=['a08_ventral_source_sha256','a08_ventral_stack_source_sha256','a08_relief_source_sha256']
            if mode in ('revision-refuerzos','revision-piel','revision-dorsal','revision-satinado'):keys.append('a08_aft_source_sha256')
            if mode in ('revision-piel','revision-dorsal','revision-satinado'):
                if info.get('a08_aft_review')!='aft-v1':continue
                keys.append('a08_skin_source_sha256')
            if mode in ('revision-dorsal','revision-satinado'):
                if info.get('a08_skin_review')!='skin-v1':continue
                keys.append('a08_dorsal_source_sha256')
            if mode=='revision-satinado':
                if info.get('a08_dorsal_review')!='dorsal-v1':continue
                keys.append('a08_satin_source_sha256')
            if not all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in keys):continue
        href = '?unidad=a08' + ('&amp;arte=' + mode if mode else '')
        links.append('<a data-a08-mode="' + mode + '" href="' + href + '">' + html.escape('Modelo final V1.11.0' if production_menu and not mode else label) + '</a>')
        if production_menu and not mode:
            links.append('<a data-a08-mode="base" href="?unidad=a08&amp;arte=base">Referencia histórica · V1.10.3</a>')
    if info.get('a08_engine_macro') == 'rear-pair-v1' and info.get('a08_exhaust_review') == 'conformal-v1':
        links.append('<a data-a08-view="motores" href="?unidad=a08&amp;arte=revision-motores&amp;vista=motores">Motores · acercamiento</a>')
    if info.get('a08_rounded_profile')=='rounded-v1' and info.get('a08_satin_review')=='satin-v1' and re.fullmatch('[a-f0-9]{64}',info.get('a08_rounded_profile_source_sha256','')) and any('data-a08-mode="revision-satinado"' in link for link in links):
        links.append('<a data-a08-profile="refinado" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=refinado">Morro refinado · revisión</a>')
        integral_keys=('a08_seam_source_sha256','a08_fin_source_sha256','a08_sculpt_source_sha256','a08_fin_finish_source_sha256','a08_machined_source_sha256','a08_optical_source_sha256','a08_integral_source_sha256')
        if info.get('a08_integral_airframe')=='integral-v1' and info.get('a08_combined_sculpt')=='sculpt-v1' and info.get('a08_seam_cache')=='exact-v1' and any('data-a08-mode="revision-satinado"' in link for link in links) and all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in integral_keys) and hashlib.sha256(''.join(info[key] for key in integral_keys).encode('ascii')).hexdigest()==info.get('a08_integral_identity_sha256'):
            links.append('<a data-a08-sculpt="escultura" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=escultura">Escultura aerodinámica · revisión</a>')
            links.append('<a data-a08-integral="integral" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=integral">Acabado integral · revisión</a>')
            dorsal_keys=('a08_spine_source_sha256','a08_integral_dorsal_source_sha256')
            if info.get('a08_integral_dorsal')=='dorsal-integral-v1' and all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in dorsal_keys) and hashlib.sha256((info['a08_integral_identity_sha256']+''.join(info[key] for key in dorsal_keys)).encode('ascii')).hexdigest()==info.get('a08_integral_dorsal_identity_sha256'):
                links.append('<a data-a08-integral-dorsal="integral-dorsal" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=integral-dorsal">Integral dorsal · revisión</a>')
                latch_keys=('a08_latch_source_sha256','a08_integral_latches_source_sha256')
                if info.get('a08_integral_latches')=='latches-integral-v1' and all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in latch_keys) and hashlib.sha256((info['a08_integral_dorsal_identity_sha256']+''.join(info[key] for key in latch_keys)).encode('ascii')).hexdigest()==info.get('a08_integral_latches_identity_sha256'):
                    links.append('<a data-a08-integral-latches="integral-latches" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=integral-latches">Integral cierres · revisión</a>')
                    coat_keys=('a08_wing_coating_source_sha256','a08_coated_airframe_source_sha256')
                    if info.get('a08_integral_coated')=='coated-integral-v1' and all(re.fullmatch('[a-f0-9]{64}',info.get(key,'')) for key in coat_keys) and hashlib.sha256((info['a08_integral_latches_identity_sha256']+''.join(info[key] for key in coat_keys)).encode('ascii')).hexdigest()==info.get('a08_integral_coated_identity_sha256'):
                        links.append('<a data-a08-integral-coated="integral-coated" href="?unidad=a08&amp;arte=revision-satinado&amp;morro=integral-coated">Integral revestido · revisión</a>')
    if production_menu and not any('data-a08-integral-coated="integral-coated"' in link for link in links):
        production_menu=False
        links=[link.replace("Modelo final V1.11.0","Estándar") for link in links if 'data-a08-mode="base"' not in link]
    a08_menu = '<section id="tarvoka-a08-review-menu" hidden aria-label="Acabados de A08"><strong>' + ('A08 V1.11.0 · modelo oficial y archivo técnico' if production_menu else 'Acabados A08 · no finales') + '</strong>' + ''.join(links) + '</section>'
a02_menu = """<script>
(() => {
  const alias = (new URLSearchParams(location.search).get('unidad') || '').trim().toLowerCase();
  if (!['m06','submarine','submarino'].includes(alias) && !['a02','fpv','destroyer','patrol','a07','fighter','caza','a08','bomber','bombardero','medico','infantry_medic','logistico','infantry_logistic','m01','m07','landing_ship','m08','usv','m04','frigate','fragata','m02','missile_boat','lancha_misilera','m03','corvette','corbeta','a03','loitering','municion_merodeadora','a06','transport_heli','helicoptero_transporte','francotirador','sniper','infantry_sniper','g05','ingeniero','infantry_engineer'].includes(alias)) return;
  const navs = [...document.querySelectorAll('nav[aria-label="Navegacion TARVOKA Estudio 3D"]')];
  const badge = document.getElementById('tarvoka-engineer-build');
  if (!badge || !navs.length) return;
  const menu = document.createElement('details');
  menu.id = 'tarvoka-a02-compact-nav';
  menu.style.cssText = 'position:fixed;left:8px;top:8px;z-index:1001;max-width:min(330px,calc(100vw - 16px));font:600 12px system-ui,Arial,sans-serif;color:#ffe5a0;background:#14202a;border:1px solid #e1c275;border-radius:6px;box-shadow:0 2px 8px #0006';
  const summary = document.createElement('summary');
  summary.textContent = 'Estudio · menú';
  summary.style.cssText = 'padding:7px 10px;cursor:pointer';
  menu.append(summary);
  const panel = document.createElement('div');
  panel.style.cssText = 'display:grid;gap:5px;padding:0 7px 7px;max-height:65vh;overflow:auto';
  for (const nav of navs) {
    nav.style.cssText = 'position:static;margin:0';
    const link = nav.querySelector('a');
    if (link) link.style.cssText = 'display:block;padding:6px 8px;color:#ffe5a0;background:#111d2e;border:1px solid #e1c275;border-radius:4px;text-decoration:none;font-size:12px;overflow-wrap:anywhere';
    panel.append(nav);
  }
  badge.style.cssText = 'position:static;padding:5px 3px;font:600 11px system-ui,Arial,sans-serif;color:#ffe3a5;overflow-wrap:anywhere';
  const a08ReviewMenu = document.getElementById('tarvoka-a08-review-menu');
  if (a08ReviewMenu && ['a08','bomber','bombardero'].includes(alias)) {
    const query = new URLSearchParams(location.search);
    const requested = (query.get('arte') || '').trim().toLowerCase();
    const links = [...a08ReviewMenu.querySelectorAll('a[data-a08-mode]')];
    const active = links.some(link => link.dataset.a08Mode === requested) ? requested : (links.some(link=>link.dataset.a08Mode==='base') && requested && requested!=='final' ? 'base' : '');
    const macroLink = a08ReviewMenu.querySelector('a[data-a08-view="motores"]');
    const profileLink = a08ReviewMenu.querySelector('a[data-a08-profile="refinado"]');
    const profileActive = !!profileLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'refinado';
    const sculptLink = a08ReviewMenu.querySelector('a[data-a08-sculpt="escultura"]');
    const integralLink = a08ReviewMenu.querySelector('a[data-a08-integral="integral"]');
    const sculptActive = !!sculptLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'escultura';
    const integralActive = !!integralLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'integral';
    const dorsalLink = a08ReviewMenu.querySelector('a[data-a08-integral-dorsal="integral-dorsal"]');
    const latchesLink = a08ReviewMenu.querySelector('a[data-a08-integral-latches="integral-latches"]');
    const dorsalActive = !!dorsalLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'integral-dorsal';
    const latchesActive = !!latchesLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'integral-latches';
    const coatedLink = a08ReviewMenu.querySelector('a[data-a08-integral-coated="integral-coated"]');
    const coatedActive = !!coatedLink && active === 'revision-satinado' && (query.get('morro') || '').trim().toLowerCase() === 'integral-coated';
    const macroActive = !!macroLink && active === 'revision-motores' && (query.get('vista') || '').trim().toLowerCase() === 'motores';
    a08ReviewMenu.style.cssText = 'display:grid;gap:5px;padding:7px 0;border-top:1px solid #e1c275';
    for (const link of links) {
      const mode = link.dataset.a08Mode;
      const target = new URLSearchParams({unidad:alias});
      if (mode) target.set('arte',mode);
      link.href = '?' + target.toString();
      link.style.cssText = 'display:block;padding:9px 8px;color:#ffe5a0;background:#111d2e;border:1px solid #e1c275;border-radius:4px;text-decoration:none;min-height:24px';
      if (mode === active && !macroActive && !profileActive && !sculptActive && !integralActive && !dorsalActive && !latchesActive && !coatedActive) {
        link.setAttribute('aria-current','page');
        link.style.fontWeight = '700';
        link.style.background = '#394355';
      }
    }
    if (macroLink) {
      macroLink.href = '?' + new URLSearchParams({unidad:alias,arte:'revision-motores',vista:'motores'}).toString();
      macroLink.style.cssText = 'display:block;padding:9px 8px;color:#ffe5a0;background:#111d2e;border:1px solid #e1c275;border-radius:4px;text-decoration:none;min-height:24px';
      if (macroActive) {
        macroLink.setAttribute('aria-current','page');
        macroLink.style.fontWeight = '700';
        macroLink.style.background = '#394355';
      }
    }
    if (profileLink) {
      profileLink.href = '?' + new URLSearchParams({unidad:alias,arte:'revision-satinado',morro:'refinado'}).toString();
      profileLink.style.cssText = 'display:block;padding:9px 8px;color:#ffe5a0;background:#111d2e;border:1px solid #e1c275;border-radius:4px;text-decoration:none;min-height:24px';
      if (profileActive) {
        profileLink.setAttribute('aria-current','page');
        profileLink.style.fontWeight = '700';
        profileLink.style.background = '#394355';
      }
    }
    for (const [link,key,selected] of [[sculptLink,'escultura',sculptActive],[integralLink,'integral',integralActive],[dorsalLink,'integral-dorsal',dorsalActive],[latchesLink,'integral-latches',latchesActive],[coatedLink,'integral-coated',coatedActive]]) {
      if (!link) continue;
      link.href = '?' + new URLSearchParams({unidad:alias,arte:'revision-satinado',morro:key}).toString();
      link.style.cssText = 'display:block;padding:9px 8px;color:#ffe5a0;background:#111d2e;border:1px solid #e1c275;border-radius:4px;text-decoration:none;min-height:24px';
      if (selected) {
        link.setAttribute('aria-current','page');
        link.style.fontWeight = '700';
        link.style.background = '#394355';
      }
    }
    a08ReviewMenu.hidden = false;
    panel.append(a08ReviewMenu);
  }
  panel.append(badge);
  menu.append(panel);
  document.body.append(menu);
})();
</script>"""
viewer.write_text(page.replace('</body>', badge + a08_menu + a02_menu + '\n</body>'), encoding='utf-8')
assert commit[:12] in viewer.read_text(encoding='utf-8')
with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as output:
    output.write('source_commit=' + commit + '\n')
    output.write('bundle_sha256=' + info['bundle_sha256'] + '\n')
    output.write('weather_v21_identity_sha256=' + info.get('weather_v21_identity_sha256','') + '\n')
    output.write('patrol_revision=' + info['patrol'] + '\n')
    output.write('patrol_source_sha256=' + info['patrol_source_sha256'] + '\n')
    output.write('m08_edition=' + info.get('m08_revision', '') + '\n')
    output.write('m07_edition=' + info.get('m07', '') + '\n')
    output.write('m07_inspection_profile=' + info.get('m07_inspection_profile', '') + '\n')
    output.write('m07_source_sha256=' + info.get('m07_source_sha256', '') + '\n')
    output.write('m07_controls_sha256=' + info.get('m07_controls_sha256', '') + '\n')
    output.write('m03_edition=' + info.get('m03', '') + '\n')
    output.write('m03_source_sha256=' + info.get('m03_source_sha256', '') + '\n')
    output.write('m03_controls_sha256=' + info.get('m03_controls_sha256', '') + '\n')
    output.write('m03_frame_sha256=' + info.get('m03_frame_sha256', '') + '\n')
    output.write('guard_navigation_sha256=' + info.get('guard_navigation_sha256', '') + '\n')
    output.write('a07_edition=' + info.get('a07', '') + '\n')
    output.write('a08_edition=' + info.get('a08', '') + '\n')
    output.write('a08_source_sha256=' + info.get('a08_source_sha256', '') + '\n')
    output.write('a08_finish_source_sha256=' + info.get('a08_finish_source_sha256', '') + '\n')
    output.write('a08_exhaust_source_sha256=' + info.get('a08_exhaust_source_sha256', '') + '\n')
    output.write('a08_exhaust_review=' + info.get('a08_exhaust_review', '') + '\n')
    output.write('a08_engine_macro=' + info.get('a08_engine_macro', '') + '\n')
    output.write('a08_neutral_source_sha256=' + info.get('a08_neutral_source_sha256', '') + '\n')
    output.write('a08_neutral_review=' + info.get('a08_neutral_review', '') + '\n')
    output.write('a08_wing_seated_source_sha256=' + info.get('a08_wing_seated_source_sha256', '') + '\n')
    output.write('a08_wing_source_sha256=' + info.get('a08_wing_source_sha256', '') + '\n')
    output.write('a08_wing_review=' + info.get('a08_wing_review', '') + '\n')
    output.write('a08_ventral_source_sha256=' + info.get('a08_ventral_source_sha256', '') + '\n')
    output.write('a08_ventral_review=' + info.get('a08_ventral_review', '') + '\n')
    output.write('a08_ventral_stack_source_sha256=' + info.get('a08_ventral_stack_source_sha256', '') + '\n')
    output.write('a08_relief_source_sha256=' + info.get('a08_relief_source_sha256', '') + '\n')
    output.write('a08_relief_review=' + info.get('a08_relief_review', '') + '\n')
    output.write('a08_aft_source_sha256=' + info.get('a08_aft_source_sha256', '') + '\n')
    output.write('a08_aft_review=' + info.get('a08_aft_review', '') + '\n')
    output.write('a08_skin_source_sha256=' + info.get('a08_skin_source_sha256', '') + '\n')
    output.write('a08_skin_review=' + info.get('a08_skin_review', '') + '\n')
    output.write('a08_dorsal_source_sha256=' + info.get('a08_dorsal_source_sha256', '') + '\n')
    output.write('a08_dorsal_review=' + info.get('a08_dorsal_review', '') + '\n')
    output.write('a08_satin_source_sha256=' + info.get('a08_satin_source_sha256', '') + '\n')
    output.write('a08_satin_review=' + info.get('a08_satin_review', '') + '\n')
    output.write('a08_rounded_profile=' + info.get('a08_rounded_profile', '') + '\n')
    output.write('a08_rounded_profile_source_sha256=' + info.get('a08_rounded_profile_source_sha256', '') + '\n')
    output.write('a08_integral_airframe=' + info.get('a08_integral_airframe', '') + '\n')
    output.write('a08_integral_identity_sha256=' + info.get('a08_integral_identity_sha256', '') + '\n')
    output.write('a08_integral_dorsal=' + info.get('a08_integral_dorsal', '') + '\n')
    output.write('a08_integral_dorsal_identity_sha256=' + info.get('a08_integral_dorsal_identity_sha256', '') + '\n')
    output.write('a08_integral_latches=' + info.get('a08_integral_latches', '') + '\n')
    output.write('a08_integral_latches_identity_sha256=' + info.get('a08_integral_latches_identity_sha256', '') + '\n')
    output.write('a08_production_identity_sha256=' + info.get('a08_production_identity_sha256', '') + '\n')
    output.write('a08_release=' + info.get('a08_release', '') + '\n')
    output.write('a08_integral_coated_identity_sha256=' + info.get('a08_integral_coated_identity_sha256', '') + '\n')
    output.write('a08_integral_coated=' + info.get('a08_integral_coated', '') + '\n')
    output.write('a07_source_sha256=' + info.get('a07_source_sha256', '') + '\n')
    output.write('medic_revision=' + info['medic_preview_revision'] + '\n')
    output.write('medic_sculpt_sha=' + info['medic_preview_sculpt_sha256'] + '\n')
    output.write('medic_kit_sha=' + info['medic_preview_kit_sha256'] + '\n')
    output.write('sniper_revision=' + info['sniper_preview_revision'] + '\n')
    output.write('sniper_art_source=' + info['sniper_art_source_commit'] + '\n')
    output.write('sniper_sculpt_sha=' + info['sniper_preview_sculpt_sha256'] + '\n')
    output.write('sniper_kit_sha=' + info['sniper_preview_kit_sha256'] + '\n')
print('Verified shared Studio export source:', info['engineer'], commit, 'A07:', info.get('a07', 'not included'))
PY
