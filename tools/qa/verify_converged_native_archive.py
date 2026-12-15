#!/usr/bin/env python3
"""Audit converged native CI evidence, not physical-device or release approval."""
import argparse
import io
import json
import math
from pathlib import Path, PurePosixPath
import re
import qa_evidence_types as evidence
from PIL import Image
from verify_combined_qa_archive import Archive, ART_PASS, TAGS, need, sha, image_bytes, tree_from_inventory, unique_json

SOURCE = 'b92b4843cd7f6274c869a0a66f8b9d440899bd69'
TREE = '9501b00672fd19544300e06f73e03a74881f237c'
COUNT = 2148
# Exact static or dynamic receipts in the pinned native harness.
PATTERNS = {
    'test_a03_loitering_art_v1': re.escape(ART_PASS),
    'test_audio_settings_safe_area_composition': 'PASS 28 audio controls across four safe samples; draft retention, single commit, failed save rollback and unchanged battle',
    'test_sfx_unified_actual_main': r'Unified actual Main: checks=[1-9][0-9]* failures=0',
    'test_sfx_baked_bank': 'SFX baked bank: 67 cues, 18 loops, 3352912 PCM bytes, failures=0',
    'test_sfx_foundation_v1': r'SFX bank: 67 cues, [1-9][0-9]* profiles, [1-9][0-9]* PCM bytes, failures=0',
    'test_sfx_mix_headroom': 'SFX headroom: failures=0',
    'test_sfx_live_battle': 'SFX live battle: failures=0',
    'test_sfx_m02_tactical': 'M02 SFX tactical: failures=0',
    'test_sfx_a08_payload': 'A08 SFX payload: failures=0',
    'test_mobile_safe_viewport_rebase': 'PASS real HUD viewport resize recovers native measurements without changing battle or saves',
    'test_mobile_safe_menu_content': 'PASS safe menu geometry is idempotent, rejects invalid bounds, restores styles and leaves battle authority unchanged',
    'test_mobile_safe_embedded_dialogs': 'PASS embedded dialog geometry does not change battle or saved profile authority',
    'test_mobile_safe_inspection_layout': 'PASS live 3D inspection cards and camera shortcuts fit safe rect without resizing map or changing battle',
    'test_official_brand_menus': 'PASS official brand home and save selection: fictional planet icon, functional routes, live scenario preview and safe slots',
    'test_a03_confirmed_actions': 'PASS A03 CONFIRMED PUBLIC ACTIONS AND LIVE MAP',
    'test_m06_mixed_naval': 'PASS MIXED NAVAL: M02/M06 real orders, independent controllers, fog, wreck ownership and cleanup',
    'test_3d_quality_audio_scope': 'PASS 3D quality switches preserve live audio scope; detached high-quality preview releases authority and tactical state stays unchanged',
    'test_live_battle_four_biomes_v20': 'PASS TARVOKA_3D_FOUR_BIOMES_V20: 4 true mesh biomes, 10x8/24x18/40x30, fog secrecy, 3D mobile battle controls, main save, bounded GPU resources',
    'test_m04_confirmed_motion_v1': 'PASS M04 confirmed motion: authoritative moves, incoming/outgoing effects, defeat, forged receipts and fog',
    'test_m08_confirmed_motion_v1': 'PASS M08 confirmed motion: authoritative moves, one-way consumption, defeat, forged receipts and fog',
    'test_campaign_c02_render': 'PASS C02 OpenGL render: two landscape sizes, 12 screenshots, fixed controls, unknown-cell privacy and real extraction',
    'test_playable_campaign_ui': r'Playable Campaign C01: UI, turn bridge, dialogue, victory and isolated save PASS\.',
    'test_android_active_battle_reference': 'PASS active battle reference: real controls, three legal turns, manual and automatic save parity',
    'test_android_pending_order_reference': 'PASS pending order reference: cancellation, two real moves, uncommitted cold reset and save parity',
}
ACTIVE = 'home end_initial menu_after_first save resume end_after_first home_relaunch end_relaunch'.split()
PENDING = 'home end_initial select_a preview_a cancel_a restage_a confirm_a select_b preview_b home_cold unselected_b_dest select_b_cold restage_b confirm_b'.split()
C02 = {f'{w}x{h}_{tag}.png': (w,h) for w,h in ((960,540),(1280,720))
       for tag in 'briefing initial staged contacts extraction completed'.split()}
FAIL = re.compile(r'SCRIPT ERROR:|Parse Error:|Assertion failed|Import failed', re.I)


def receipt(log, pattern, name):
    need(not FAIL.search(log), 'Engine failure: '+name)
    need(sum(re.fullmatch(pattern, line) is not None for line in log.splitlines())==1, 'Missing or repeated receipt: '+name)


def canonical(value):
    return json.dumps(value, sort_keys=True, allow_nan=False, separators=(',', ':'))


def reference(raw, controls, states):
    r = evidence.parse(raw)
    need(isinstance(r,dict) and set(r)=={'schema','battle_view','canvas','physical','points',*states}, 'Reference fields')
    need(type(r['schema']) is int and r['schema']==1 and r['battle_view']=='3d'
         and r['canvas']==[1520,720] and r['physical']==[2280,1080], 'Wrong Android 3D reference metadata')
    points = r['points']
    need(isinstance(points,dict) and set(points)==set(controls), 'Wrong reference control roster')
    for key,p in points.items():
        need(isinstance(p,list) and len(p)==2 and all(type(x) in (int,float) and math.isfinite(x) and 0<=x<=1 for x in p), 'Invalid control: '+key)
    values=[]
    for key in states:
        state=r[key]
        need(isinstance(state,dict) and evidence.same(state.get('version'),1) and evidence.same(state.get('winner'),-1) and evidence.same(state.get('faction'),0)
             and isinstance(state.get('units'),list) and bool(state['units'])
             and isinstance(state.get('terrain'),list) and bool(state['terrain']), 'Invalid saved-state reference: '+key)
        values.append(state)
    need(all(not evidence.same(a,b) for i,a in enumerate(values) for b in values[i+1:]), 'Repeated battle states')
    return sha(raw)


def verify(path, *, harness, source=SOURCE, tree=TREE, count=COUNT, extra_patterns=None):
    patterns=dict(PATTERNS)
    if extra_patterns is not None:
        need(not set(patterns)&set(extra_patterns), 'Cannot replace baseline native suites')
        patterns.update(extra_patterns)
    need(all(re.fullmatch('[0-9a-f]{40}', x) for x in (harness,source,tree)), 'Invalid Git identity')
    with Archive(path) as a:
        need((a.text('source_commit.txt').strip(),a.text('source_tree.txt').strip(),a.text('harness_commit.txt').strip())==(source,tree,harness), 'Wrong native identity')
        need(tree_from_inventory(a.read('source-tree-inventory.txt'))==(count,tree), 'Native tree inventory mismatch')
        rows=a.text('results.tsv').splitlines()
        need(len(rows)==len(patterns) and set(rows)=={'PASS\t'+x for x in patterns}, 'Wrong native suite roster')
        for test,pattern in patterns.items():
            receipt(a.text(test+'.log'),pattern,test)
        receipt(a.text('engine-version.txt'),r'4\.3\.stable\.official\.77dcf97d8','Godot version')
        for name in ('import.log','reimport.log'):
            need(not FAIL.search(a.text(name)), 'Import failure: '+name)
        receipt(a.text('bake.log'), 'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes','SFX bake')
        receipt(a.text('atlas.log'),r'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at \(768, 1536\); sha256 [0-9a-f]{64}','atlas export')
        art=unique_json(a.read('receipt.json'))
        need(art['source_commit']==source and art['revision']=='1.6.0' and art['failures']==0 and art['variants']==27
             and art['artistic_approval'] is False, 'Wrong A03 scope')
        need(art['inventory']=={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}}, 'Wrong A03 geometry')
        need(set(art['frames'])==TAGS and len(TAGS)==28, 'Wrong A03 frame roster')
        for tag,row in art['frames'].items():
            need((row['width'],row['height'])==(960,720) and image_bytes(a.read(tag+'.png'),(960,720))==row['png_sha256'], 'A03 capture mismatch: '+tag)
        refs={}
        for name,controls,states in [('android-active-3d.json',ACTIVE,('initial','after_first','after_second','after_third')),
                                     ('android-pending-3d.json',PENDING,('baseline','after_a','after_b'))]:
            refs[name]=reference(a.read(name),controls,states)
        png_names=[PurePosixPath(n).name for n in a.names if not n.endswith('/') and re.match(r'^(960x540|1280x720)_.*\.png$',PurePosixPath(n).name)]
        need(len(png_names)==12 and set(png_names)==set(C02), 'Wrong C02 frame roster')
        frames={name:image_bytes(a.read(name),size) for name,size in C02.items()}
        raw=a.read('tarvoka_biomes_v20_delta_in_battle.png')
        with Image.open(io.BytesIO(raw)) as im:
            size=im.size
            need(0<size[0]<=1280 and 0<size[1]<=800, 'Biome capture exceeds recorded viewport cap')
        biome=image_bytes(raw,size)
    return dict(status='PASS_CONVERGED_NATIVE_ARCHIVE_CONTENT_ONLY', source_commit=source, source_tree=tree,
                harness_commit=harness, tree_blobs=count, suites=len(patterns), a03_frames=28,
                android_desktop_reference_sha256=refs, c02_frame_sha256=frames, biome_frame_sha256=biome,
                physical_device_approved=False, artistic_approval=False, production_approved=False)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    parser.add_argument('--harness',required=True,help='Exact harness SHA from authenticated CI run metadata')
    args=parser.parse_args()
    print(json.dumps(verify(args.archive,harness=args.harness),sort_keys=True,indent=2))
