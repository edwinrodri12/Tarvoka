#!/usr/bin/env python3
"""Pinned A08 V1.11.0 script closure and Godot 4.3 APK resource inventory.
Not a compiler, proof of exported bytecode semantics or visual/runtime signoff.
"""
import argparse
import fnmatch
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

PINS = dict(line.split() for line in '''
A08ProductionArt ea85b455828dacee5566c72c782ab791c171d864
A08BomberV1 30b27479d2020b166b5d98156a364cdbc72b9398
A08VentralDetailStack ede24365cca9ac36ae414b5ae1d7e24b05a8b444
A08CoatedAirframeReview aa11aa29dba031cbd21cd81584355273f8941d5b
A08InspectionFinishV110 6285bd7c7ca50abab6d8b81166d073e33729cef1
A08ExhaustInspectionReview ba365b94bad2cd9960cd144c31dde16aedc455ea
A08NeutralPanelFinishReview 5e2ff081b18847e9d2390ede5ebedca0a1b2c427
A08SeatedWingJoinReview 8a0e1ba908d1704e909dff074caaf255277e2c9e
A08WingJoinFinishReview cc7fb85e6556c5e6198222fb8c33d6f80879b3d5
A08VentralServiceReview 2870779e8f98d08b363acde32445456f7010abc3
A08VentralReliefReview b821d9182a00ba8c36d0945a9aadeb78ed099044
A08AftVentralRailsReview d8b4b1301009cbb2cda4f7b8a7c7ead7b80fb39a
A08VentralSkinDetailReview f486461029272701258f69ba98f81b96643e7c14
A08DorsalControlFairingsReview 8734618a3ef96aee786d7db3113bb577b47c4af2
A08ControlSurfaceSatinReview 94a32f5d94469cf6645ded54146fd5bdb5717e21
A08IntegralLatchesReview 9f2402dd76dde76268af72c2011464146e1d6522
A08WingPanelCoatingPrototype d3060b8a96db7bd314116b23f9ccf3691c7dd7b9
A08IntegralDorsalReview b82f929325632b26c6e39606f802aecd9ae898fd
A08WingLatchGeometryPrototype 7df86e364dffd92285f294fd726887d3d96fa3ad
VisualStyle 0d2827dc64991655826ba59a03a86c6bf4c7fc83
A08IntegralAirframeReview 7d04b4d33e76a2ecbc1197c9baeef8804abd54cb
A08DorsalSpineFinishPrototype de8d876400819c5ac604c36b035edf0482938e4b
WinterBattleBiome ce68295230ed91827a885291c6474552d9d7ac93
UnitModels3D fe2797bd6c00d1751ab8b9a64431f64644f050cd
A08MachinedAirframeReview 0dc14c474a968b62ce2215fc711d6782100b88c5
A08CanopyOpticalFinishPrototype d804b9deca8127be863fabb52651eb90e9223ee9
A08CombinedAirframeSculpt 0dc2422c22e326b92a92c2930718919a9f484bf1
A08FinPanelFinishPrototype c194e015b11089a77cb72012e3e1b668862e9952
A08ForwardProfilePrototype d3bb73247c52529556de4187b95b5078550d9d89
A08NoseSeamPrototype 8ffa6a11de74215d32f4de9b8d89014fe1e77f7c
A08ConformalFinPanelsPrototype 1b0409ab5fc17a50829edf9e3a34a82f41484057
'''.strip().splitlines())
MAX_SCRIPT = 8 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def git_blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def source(root):
    root = Path(root)
    preset = (root/'export_presets.cfg').read_text()
    section = preset.split('[preset.0.options]', 1)[0]
    need(re.findall(r'^export_filter="([^"]+)"$', section, re.M) == ['all_resources'], 'Expected all-resources export')
    filters = re.findall(r'^exclude_filter="([^"]*)"$', section, re.M)
    need(len(filters) == 1, 'Missing or ambiguous export exclusions')
    patterns = [p.strip() for p in filters[0].split(',') if p.strip()]
    for stem, pin in PINS.items():
        path = 'scripts/ui/'+stem+'.gd'
        need(not any(fnmatch.fnmatchcase(path, p) for p in patterns), 'Required A08 source excluded: '+path)
        need(git_blob((root/path).read_bytes()) == pin, 'Pinned A08 source changed: '+path)
    return dict(pinned_sources=len(PINS), source_blobs=PINS)


def apk(path):
    path = Path(path)
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid APK ZIP')
        need(all(n and not n.startswith('/') and '\\' not in n and '\0' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe APK path')
        rows = {}
        for stem in PINS:
            base = 'scripts/ui/'+stem
            remap, target = 'assets/'+base+'.gd.remap', 'assets/'+base+'.gdc'
            need(remap in names and target in names, 'Missing compiled A08 dependency: '+stem)
            need(z.getinfo(remap).file_size <= 4096 and 12 < z.getinfo(target).file_size <= MAX_SCRIPT, 'Invalid A08 resource size: '+stem)
            expected = ('[remap]\n\npath="res://'+base+'.gdc"\n').encode()
            need(z.read(remap) == expected, 'Unexpected A08 remap: '+stem)
            raw = z.read(target)
            need(raw[:8] == b'GDSC\x64\0\0\0' and struct.unpack_from('<I',raw,8)[0] <= MAX_SCRIPT, 'Unexpected Godot 4.3 token header: '+stem)
            rows[stem] = hashlib.sha256(raw).hexdigest()
    with path.open('rb') as f:
        digest = hashlib.file_digest(f,'sha256').hexdigest()
    return dict(compiled_dependencies=len(rows), compiled_sha256=rows, apk_sha256=digest)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('root',type=Path)
    p.add_argument('--apk',type=Path)
    a = p.parse_args()
    try:
        row = source(a.root)
        if a.apk: row.update(apk(a.apk))
        print(json.dumps(dict(schema=1,status='PASS',scope='Exact A08 source pins and compiled resource inventory only',**row),indent=2))
    except (OSError,ValueError,KeyError,struct.error,zipfile.BadZipFile) as exc:
        p.exit(1,'A08 export audit failed: '+str(exc)+'\n')


if __name__=='__main__':main()
