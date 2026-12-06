"""Validate M03 tactical evidence after all real Godot suites finish.
Checks source identity, decoded actual framebuffer and phase contrast.
Does not claim Android performance or public Studio deployment.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

from review_m01_evidence import _smoke_rgb_samples
from review_m07_cross_proof import opaque_rgb_sha

MARKERS={
    'native.log':'PASS M03 tactical: existing role, fleet LOD, two fog viewers, actual water move and combat, two captures',
    'playback.log':'PASS M03 public playback: navigation, observed guards, delayed combat, confirmed sink and refresh',
    'receipts.log':'PASS M03 committed receipt bridge: real engine move and fatal attack, exact identity, mutation, fog and wreck refresh',
    'live.log':'PASS M03 live map: real player preview, cancel, movement, attack, wreck refresh, detailed and fast AI',
}
LIVE_MARKER='M03 LIVE RASTERS: five actual shared viewport captures and two same-camera phase comparisons'
FRAMES={'fleet.png','combat.png','live-move.png','live-settled.png','live-fire.png','live-sinking.png','live-ai-impact.png'}
PAIRS=(('live-move.png','live-settled.png'),('live-fire.png','live-sinking.png'))
RECEIPTS={
    'source-sha256.txt':{
        'scripts/ui/M03CorvetteV1.gd','scripts/ui/BattleTerrain3D.gd','scripts/ui/FactionIdentity.gd',
        'scripts/core/BattleSession.gd','scripts/core/BattleActions.gd','scripts/core/ModernArsenal.gd',
        'scripts/core/MoveActions.gd','scripts/core/UnitRoles.gd','scripts/core/UnitRosterContract.gd',
        'scripts/core/Visibility.gd','tests/test_m03_tactical_v1.gd'},
    'playback-sha256.txt':{'scripts/ui/M03BattleMotionV1.gd','tests/test_m03_battle_motion_v1.gd'},
    'receipts-sha256.txt':{'scripts/ui/M03BattleReceiptsV1.gd','tests/test_m03_battle_receipts_v1.gd'},
    'live-sha256.txt':{'scripts/ui/Battle3DMapView.gd','scripts/ui/TouchBoard.gd','scripts/ui/Battle3DOrders.gd','tests/test_m03_live_map_v1.gd'},
    'dependencies-sha256.txt':{
        'scripts/core/BasicAI.gd','scripts/core/Combat.gd','scripts/core/Rules.gd','scripts/core/AIObservation.gd',
        'scripts/ui/VisualStyle.gd','scripts/ui/InfantryGroundContact.gd','scripts/ui/InfantryEngineerBattleIndexController.gd',
        'scripts/ui/CampOrderPlayback3D.gd','tools/review_m03_tactical_proof.py','tools/test_review_m03_tactical_proof.py',
        'tools/review_m01_evidence.py','tools/review_m07_cross_proof.py','.github/workflows/m03-tactical-qa.yml',
        # Shared direct dependencies affecting movement, combat, visibility,
        # terrain contact and coexistence with other tactical unit drivers.
        'scripts/core/CampTactics.gd',
        'scripts/core/CampServices.gd',
        'scripts/core/CampCombat.gd',
        'scripts/core/CombatDoctrine.gd',
        'scripts/core/TerrainTactics.gd',
        'scripts/core/Domains.gd',
        'scripts/core/Turns.gd',
        'scripts/core/RelayControl.gd',
        'scripts/core/UrbanEconomy.gd',
        'scripts/core/Logistics.gd',
        'scripts/core/OpeningBalance.gd',
        'scripts/core/Weather.gd',
        'scripts/core/SupplyNavigation.gd',
        'scripts/core/SupplyStrategy.gd',
        'scripts/core/AIInfluence.gd',
        'scripts/core/CampPlanner.gd',
        'scripts/core/TacticalHints.gd',
        'scripts/ui/BattleReviewVisibility.gd',
        'scripts/ui/TerrainVisualMapBridge3D.gd',
        'scripts/ui/TerrainSurfaceFinish3D.gd',
        'scripts/ui/TerrainSurfaceSampler3D.gd',
        'scripts/ui/TerrainStudioRoadShore3D.gd',
        'scripts/ui/WinterBattleBiome.gd',
        'scripts/ui/BattleWeather3D.gd',
        'scripts/ui/BattleTerrainPicker3D.gd',
        'scripts/ui/BattleRanges3D.gd',
        'scripts/ui/InfantryGuardLod8Review.gd',
        'scripts/ui/InfantryEngineerLod8IndexReview.gd',
        'scripts/ui/M07LandingShipV1.gd',
        'scripts/ui/PatrolBattleActionsV1.gd',
        'scripts/ui/A08BomberV1.gd',
        'scripts/ui/A08WreckContinuity.gd',
        'scripts/ui/A08AIAttackReceipt.gd',
        'scripts/ui/A08AIMoveReceipt.gd',
        'scripts/ui/A08PayloadImpact3D.gd',
        'scripts/ui/UnitModels3D.gd',
    },
}

def need(ok,message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def verify_trigger_coverage(raw):
    """Keep both explicit CI path filters in lockstep with the receipt manifest."""
    expected=set().union(*RECEIPTS.values())
    for event in ('pull_request','push'):
        match=re.search(r'^  '+event+r':\n(.*?)(?=^  \w+:|\Z)',raw,re.M|re.S)
        need(match is not None,'missing workflow trigger: '+event)
        block=match.group(1)
        need(block.count('    paths:\n')==1,'missing or duplicate paths: '+event)
        entries=re.findall(r"(?m)^      - '([^']+)'$",block)
        need(len(entries)==len(set(entries)),'duplicate workflow path: '+event)
        need(set(entries)==expected,'workflow receipt path mismatch: '+event)

def record_dependencies(root, source):
    """Write exact sorted SHA256 receipts; never emit a partial manifest."""
    root=Path(root); source=Path(source)
    verify_trigger_coverage((source/'.github/workflows/m03-tactical-qa.yml').read_text())
    name='dependencies-sha256.txt'
    lines=[f'{sha((source/path).read_bytes())}  {path}\n' for path in sorted(RECEIPTS[name])]
    (root/name).write_text(''.join(lines))
    return len(lines)

def verify_receipt(raw, paths, source):
    actual={}
    for line in raw.decode().splitlines():
        m=re.fullmatch(r'([a-f0-9]{64})  ([A-Za-z0-9_./-]+)',line)
        need(m is not None and m[2] in paths and m[2] not in actual,'unexpected or duplicate source receipt')
        actual[m[2]]=m[1]
    need(set(actual)==paths,'missing source receipt')
    need(all(sha((source/path).read_bytes())==digest for path,digest in actual.items()),'source hash mismatch')
    return actual

def verify_log(raw, marker):
    text=raw.decode()
    need('Godot Engine v4.3.stable.' in text,'wrong Godot version')
    need(text.splitlines().count(marker)==1,'missing or duplicate success marker')
    need(not re.search(r'(?im)^\s*(?:ERROR:|SCRIPT ERROR:|Parse Error:|FAIL\b|FAILED\b)',text),'failed tactical log')

def check_phase_pairs(samples):
    differences={}
    for a,b in PAIRS:
        first,second=samples[a],samples[b]
        need(len(first)==len(second)>0,'incompatible phase rasters')
        changed=sum(sum(abs(x-y) for x,y in zip(p,q))>=13 for p,q in zip(first,second))
        need(changed>12,'missing actual phase contrast: '+a+' / '+b)
        differences[a+' / '+b]=changed
    return differences

def audit(root, source, checkout):
    root=Path(root); source=Path(source)
    need(bool(re.fullmatch('[a-f0-9]{40}',checkout)) and (root/'checkout.txt').read_text().strip()==checkout,'checkout identity mismatch')
    verify_trigger_coverage((source/'.github/workflows/m03-tactical-qa.yml').read_text())
    identities={}
    for name,paths in RECEIPTS.items():
        current=verify_receipt((root/name).read_bytes(),paths,source)
        need(not (identities.keys() & current.keys()),'duplicate receipt across groups')
        identities.update(current)
    logs={}
    for name,marker in MARKERS.items():
        data=(root/name).read_bytes()
        verify_log(data,marker)
        if name=='live.log':
            need(data.decode().splitlines().count(LIVE_MARKER)==1,'missing live raster marker')
        logs[name]=sha(data)
    need({p.name for p in root.glob('*.png')}==FRAMES,'unexpected framebuffer inventory')
    frames={}; samples={}
    for name in sorted(FRAMES):
        data=(root/name).read_bytes()
        need(len(data)>24 and data[:8]==b'\x89PNG\r\n\x1a\n' and int.from_bytes(data[16:20],'big')==900 and int.from_bytes(data[20:24],'big')==650,'invalid framebuffer dimensions')
        digest=opaque_rgb_sha(data)
        samples[name]=_smoke_rgb_samples(data,step=3)
        need(len(set(samples[name]))>1,'uniform sampled raster')
        frames[name]={'png_sha256':sha(data),'rgb_sha256':digest,'sampled_colors':len(set(samples[name]))}
    need(len({x['rgb_sha256'] for x in frames.values()})==len(FRAMES),'reused decoded framebuffer')
    return {'schema':2,'checkout':checkout,'source_hashes':identities,'logs':logs,'frames':frames,'same_camera_changed_samples':check_phase_pairs(samples)}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root',type=Path)
    parser.add_argument('--source',type=Path,required=True)
    parser.add_argument('--checkout',required=True)
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--verify',action='store_true')
    mode.add_argument('--record-dependencies',action='store_true')
    args=parser.parse_args()
    if args.record_dependencies:
        need(bool(re.fullmatch('[a-f0-9]{40}',args.checkout)) and (args.root/'checkout.txt').read_text().strip()==args.checkout,'checkout identity mismatch')
        count=record_dependencies(args.root,args.source)
        print('PASS M03 dependency receipt recorded:',count,'source hashes')
        return
    result=audit(args.root,args.source,args.checkout)
    target=args.root/'tactical-proof.json'
    if args.verify:
        need(json.loads(target.read_text())==result,'tactical proof mismatch')
    else:
        target.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print('PASS independent M03 tactical evidence:',len(result['source_hashes']),'source hashes,',len(result['frames']),'real rasters,',result['same_camera_changed_samples'])

if __name__=='__main__':
    main()
