"""Extract only the exact root Godot WebGL files from an immutable Actions ZIP."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import tempfile
import subprocess
from zipfile import ZipFile
from review_a08_pck import json_unique, inspect_pack, SIX_MODE_EXTRA

ROOTS = {'index.html','index.js','index.wasm','index.pck','index.png','index.audio.worklet.js','studio-version.json'}
SOURCES = {
    'a08_source_sha256':'A08BomberV1.gd',
    'a08_finish_source_sha256':'A08InspectionFinishV110.gd',
    'a08_exhaust_source_sha256':'A08ExhaustInspectionReview.gd',
    'a08_neutral_source_sha256':'A08NeutralPanelFinishReview.gd',
    'a08_wing_seated_source_sha256':'A08SeatedWingJoinReview.gd',
    'a08_wing_source_sha256':'A08WingJoinFinishReview.gd',
}
CAPS = {'a08_optional_review':'structural-v1','a08_cockpit_review':'conformal-v1',
        'a08_exhaust_review':'conformal-v1','a08_neutral_review':'neutral-v1',
        'a08_wing_review':'wing-v1','a08_engine_macro':'rear-pair-v1'}

# The production manifest exposes relief and aft together; there is no
# independently certified eight-mode archive. The expected capability ceiling
# is supplied outside the archive, never inferred from its own claims.
LAYERS = {
    7: ({'a08_ventral_review':'ventral-v1'},
        {'a08_ventral_source_sha256':'A08VentralServiceReview.gd'}),
    9: ({'a08_relief_review':'relief-v1','a08_aft_review':'aft-v1'},
        {'a08_ventral_stack_source_sha256':'A08VentralDetailStack.gd',
         'a08_relief_source_sha256':'A08VentralReliefReview.gd',
         'a08_aft_source_sha256':'A08AftVentralRailsReview.gd'}),
    10: ({'a08_skin_review':'skin-v1'},
         {'a08_skin_source_sha256':'A08VentralSkinDetailReview.gd'}),
    11: ({'a08_dorsal_review':'dorsal-v1'},
         {'a08_dorsal_source_sha256':'A08DorsalControlFairingsReview.gd'}),
    12: ({'a08_satin_review':'satin-v1'},
         {'a08_satin_source_sha256':'A08ControlSurfaceSatinReview.gd'}),
}
LEVELS=(6,*LAYERS)

def capability_contract(expected_modes):
    need(expected_modes is None or type(expected_modes) is int and expected_modes in LEVELS,
         'Unsupported expected mode count')
    caps,pins=dict(CAPS),dict(SOURCES)
    denied=set()
    extras=list(SIX_MODE_EXTRA)
    if expected_modes is not None:
        for level,(claims,files) in LAYERS.items():
            if level<=expected_modes:
                caps.update(claims)
                pins.update(files)
                extras.extend(name.removesuffix('.gd') for name in files.values())
            else:
                denied.update(claims)
                denied.update(files)
    return caps,pins,denied,tuple(extras)


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_digest(path):
    h=hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda:stream.read(1024*1024),b''):
            h.update(block)
    return h.hexdigest()


def extract(path, dest, archive, source, bundle, source_read, expected_modes=None):
    caps,pins,denied,extra=capability_contract(expected_modes)
    need(bool(re.fullmatch('[0-9a-f]{40}',source)) and all(re.fullmatch('[0-9a-f]{64}',x) for x in (archive,bundle)), 'Invalid independent identity')
    need(0<path.stat().st_size<=512*1024*1024 and file_digest(path)==archive, 'Wrong archive ZIP digest or size')
    need(not dest.exists(), 'Refuse to overwrite destination')
    with ZipFile(path) as z:
        entries=z.infolist()
        need(len(entries)<=20000,'Oversized ZIP inventory')
        roots=[i for i in entries if i.filename in ROOTS]
        need(len(roots)==len(ROOTS) and {i.filename for i in roots}==ROOTS,'Missing or duplicate root file')
        need(sum(i.file_size for i in roots)<=256*1024*1024,'Oversized root payload')
        for i in roots:
            kind=stat.S_IFMT(i.external_attr>>16)
            need(not i.is_dir() and kind in (0,stat.S_IFREG) and 0<i.file_size<=(65536 if i.filename=='studio-version.json' else 128*1024*1024),'Invalid root member '+i.filename)
        manifest=json_unique(z.read('studio-version.json'))
        need(manifest.get('source_commit')==source and manifest.get('bundle_sha256')==bundle and manifest.get('a08')=='V1.10.3 EN REVISION','Wrong manifest identity')
        need(all(manifest.get(k)==v for k,v in caps.items()),'Missing required mode capability')
        need(not denied.intersection(manifest),'Unexpected upper mode capability or digest')
        for key,name in pins.items():
            need(manifest.get(key)==digest(source_read(source,name)), 'Wrong independent source digest '+key)
        pack=z.read('index.pck')
        need(digest(pack)==bundle,'Wrong actual PCK digest')
        # The manifest alone does not prove that all optional modules were packaged.
        compiled=inspect_pack(pack,True,extra)
        # Validate every root CRC and hash before exposing a destination.
        payload={i.filename:pack if i.filename=='index.pck' else z.read(i) for i in roots}
        files={name:{'bytes':len(data),'sha256':digest(data)} for name,data in payload.items()}
    # Stage beside the destination; failed validation never leaves a partial
    # playable archive. Preserve the legacy six-mode contract when omitted.
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.a08-replay-',dir=dest.parent) as tmp:
        staged=Path(tmp)/'verified'
        staged.mkdir()
        for name,data in payload.items():(staged/name).write_bytes(data)
        need(not dest.exists(),'Refuse to overwrite destination')
        staged.rename(dest)
    result={'source_commit':source,'bundle_sha256':bundle,'archive_sha256':archive,'files':files,'manifest':manifest,'compiled_resources':compiled}
    if expected_modes is not None:result['expected_modes']=expected_modes
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive_path',type=Path);p.add_argument('dest',type=Path)
    for key in ('archive','source','bundle'):p.add_argument('--'+key,required=True)
    p.add_argument('--receipt',required=True,type=Path)
    p.add_argument('--expected-modes',type=int,choices=LEVELS)
    args=p.parse_args()
    receipt=extract(args.archive_path,args.dest,args.archive,args.source,args.bundle,
                    lambda source,name:subprocess.check_output(['git','show',source+':scripts/ui/'+name]),args.expected_modes)
    args.receipt.write_text(json.dumps(receipt,indent=2)+'\n')
    print('PASS A08 immutable replay package',args.source,args.bundle)


if __name__=='__main__':main()
