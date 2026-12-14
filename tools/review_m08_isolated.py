"""Offline M08 V1.4 preview audit. Requires Pillow. Does not run or publish Godot."""
import argparse
import hashlib
import io
import json
import math
import re
import struct
from pathlib import Path
from zipfile import ZipFile
from PIL import Image

LIMIT = 512 * 1024 * 1024
HOST = 'CampUnifiedStudioAdapterV1'
M08 = ('M08SurfaceDroneV1', 'M08StudioControlsV1', 'M08StudioFrameV1', 'M07StudioFrameV16', HOST)
M07 = ('M07LandingShipV1', 'M07StudioControlsV1', 'M07InspectionFinishV16', 'M07InspectionDamageV16', 'M07InspectionMechanismsV16', 'M07InspectionSurfaceV16', 'M07StudioFrameV16', HOST)
PREFIX = 'scripts/ui/'
CASES = {(1280, 720, 0), (1280, 720, 3), (844, 390, 0), (844, 390, 3)}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(name):
    return bool(name) and '\\' not in name and all(p not in ('', '.', '..') for p in name.split('/'))


def archive(path, digest):
    need(path.stat().st_size <= LIMIT, 'archive size')
    need(re.fullmatch('[0-9a-f]{64}', digest) and sha(path.read_bytes()) == digest, 'archive SHA256')
    with ZipFile(path) as z:
        files = [x for x in z.infolist() if not x.is_dir()]
        need(len(files) <= 100 and len({x.filename for x in files}) == len(files), 'archive inventory')
        need(all(canonical(x.filename) for x in files) and sum(x.file_size for x in files) <= LIMIT, 'archive paths or size')
        need(z.testzip() is None, 'archive CRC')
        return {x.filename: z.read(x) for x in files}


def inventory(pack):
    need(100 <= len(pack) <= LIMIT, 'PCK size')
    magic, version, major, minor, patch, flags, base = struct.unpack_from('<4sIIIIIQ', pack)
    need((magic, version, major, minor, patch, flags) == (b'GDPC', 2, 4, 3, 0, 0), 'PCK version')
    count, = struct.unpack_from('<I', pack, 96)
    need(100 <= base <= len(pack) and 0 < count <= 20000, 'PCK index')
    pos, entries, ranges = 100, {}, []
    for _ in range(count):
        need(pos + 4 <= base, 'PCK path length')
        n, = struct.unpack_from('<I', pack, pos)
        pos += 4
        need(0 < n <= 4096 and n % 4 == 0 and pos+n+36 <= base, 'PCK path bounds')
        name = pack[pos:pos+n].rstrip(b'\0').decode('utf8')
        pos += n
        offset, size, md5, flags = struct.unpack_from('<QQ16sI', pack, pos)
        pos += 36
        start = base+offset
        need(name.startswith('res://') and canonical(name[6:]) and name not in entries, 'PCK path')
        need(flags == 0 and start <= len(pack) and size <= len(pack)-start, 'PCK resource bounds')
        entries[name] = (start, size, md5)
        if size:
            ranges.append((start, start+size))
    previous = base
    for start, end in sorted(ranges):
        need(start >= previous, 'PCK overlapping resources')
        previous = end
    view = memoryview(pack)
    for name, (start, size, md5) in entries.items():
        need(hashlib.md5(view[start:start+size]).digest() == md5, 'PCK resource MD5: '+name)
    return entries


def identity(m, commit):
    need(re.fullmatch('[0-9a-f]{40}', commit) and m['source_commit'] == commit, 'source commit')
    need(m['m08_revision'] == 'V1.4' and m['m08_tactical_revision'] == 'V1.2' and m['m08_entry'] == '?unidad=m08', 'revision')
    for key, stems in [('m08_sources_sha256', M08), ('m07_inspection_sources_sha256', M07)]:
        d = m[key]
        need(set(d) == {PREFIX+s+'.gd' for s in stems} and all(re.fullmatch('[0-9a-f]{64}', v) for v in d.values()), 'source inventory '+key)
    for s in (HOST, 'M07StudioFrameV16'):
        p = PREFIX+s+'.gd'
        need(m['m08_sources_sha256'][p] == m['m07_inspection_sources_sha256'][p], 'shared source differs')


def frame(data, size=None):
    with Image.open(io.BytesIO(data)) as image:
        need(image.format == 'PNG' and image.width*image.height <= 4_000_000, 'PNG format or size')
        need(size is None or image.size == size, 'PNG dimensions')
        image = image.convert('RGBA')
        need(image.getchannel('A').getextrema() == (255,255), 'PNG alpha')
        rgb = image.convert('RGB')
        need(any(a != b for a,b in rgb.getextrema()), 'uniform frame')
        return {'png_sha256':sha(data), 'rgb_sha256':sha(rgb.tobytes()), 'size':list(rgb.size)}


def validate_info(i, stage):
    need(i['role']=='m08_usv' and i['revision']=='1.4' and i['lod']==13 and i['stage']==stage, 'render identity')
    for key in ('same_selector','same_viewport','controls_visible','controls_in_quick_panel','generic_animation_hidden','generic_faction_hidden','water_visible'):
        need(i[key] is True, 'render flag '+key)
    need((i['factions'],i['lod_states'],i['damage_states'],i['smoke_sprites'],i['unexpected_alpha']) == (9,3,5,4,0), 'inventory')
    need(i['visible_smoke'] is (stage==3) and i['visible_fire'] is (stage==3), 'damage')
    need(i['normal_mapped_meshes']>=21 and i['visible_meshes']>=20 and i['frame_points']>=100 and i['visible_actions']>=9 and i['min_touch_height']>=44, 'render counts')
    need(i['viewport_width']>0 and i['viewport_height']>0, 'viewport')
    e=i['envelope']
    need(all(math.isfinite(e[k]) for k in ('left','right','top','bottom','min_depth','max_depth','near','far')), 'nonfinite envelope')
    need(0<=e['left']<e['right']<=1 and 0<=e['top']<e['bottom']<=1 and 0<e['near']<e['min_depth']<=e['max_depth']<e['far'], 'clipping')


def review(web, evidence, commit):
    m=json.loads(web['studio-version.json']); identity(m,commit)
    need(m['status']=='isolated-preview-not-deployed', 'preview status')
    need(m==json.loads(evidence['m08-shared/studio-version.json']), 'manifest mismatch')
    pack=web['index.pck']; need(sha(pack)==m['bundle_sha256'], 'PCK SHA256')
    entries=inventory(pack); compiled={}
    for stem in sorted(set(M08+M07)):
        path='res://'+PREFIX+stem
        for ext in ('.gd.remap','.gdc'):
            a,n,_=entries[path+ext];data=pack[a:a+n]
            need(data==('[remap]\n\npath="'+path+'.gdc"\n').encode() if ext=='.gd.remap' else len(data)>12 and data[:4]==b'GDSC', 'compiled resource '+path+ext)
            compiled[path+ext]=sha(data)
    receipt=json.loads(evidence['m08-shared/m08-assembly-receipt.json'])
    for key in ('source_commit','m08_revision','m08_tactical_revision','m08_entry','m08_sources_sha256','m07_inspection_sources_sha256'):
        need(receipt[key]==m[key], 'assembly receipt '+key)
    old=json.loads(evidence['m08-shared/tarvoka-m07-v16-source-identity.json'])
    need(old['m07_inspection_sources_sha256']==m['m07_inspection_sources_sha256'], 'M07 assembly receipt')
    reports=json.loads(evidence['m08-browser/report.json']);seen=set();frames={}
    need(len(reports)==4,'report count')
    for r in reports:
        w,h,s=r['width'],r['height'],r['stage'];case=(w,h,s)
        need(case in CASES and case not in seen,'case inventory');seen.add(case)
        need(r['source_commit']==commit and r['bundle_sha256']==m['bundle_sha256'] and r['errors']==[], 'browser identity/errors')
        validate_info(r['direct'],s)
        if s==0:
            a=r['manual'];need(a['passed'] is True and a['route']==['m08_usv','apc','m08_usv'] and a['viewport_id'] and a['initial']!=a['returned'] and len(a['focus'])==2 and all(a['focus']), 'manual selector')
        else:
            need(r['manual'] is None,'unexpected manual result')
        name=f'm08-{w}-D{s}.png';f=frame(evidence['m08-browser/'+name],(w,h))
        need(all(r[k]==f[k] for k in ('png_sha256','rgb_sha256')), 'browser frame digest')
        frames['m08-browser/'+name]=f;frames['m08-shared/'+name]=frame(evidence['m08-shared/'+name])
    need(seen==CASES,'missing case')
    for w,h in {(x,y) for x,y,_ in CASES}:
        for folder in ('m08-browser','m08-shared'):
            need(frames[f'{folder}/m08-{w}-D0.png']['rgb_sha256']!=frames[f'{folder}/m08-{w}-D3.png']['rgb_sha256'], 'duplicate damage frame')
    return {'scope':'offline isolated preview, not public deployment or Android hardware','source_commit':commit,'bundle_sha256':m['bundle_sha256'],'resource_count':len(entries),'compiled':compiled,'frames':frames,'cases':len(seen)}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('web','evidence'):
        p.add_argument(name,type=Path);p.add_argument(name+'_sha256')
    p.add_argument('source_commit')
    a=p.parse_args()
    print(json.dumps(review(archive(a.web,a.web_sha256),archive(a.evidence,a.evidence_sha256),a.source_commit),indent=2))


if __name__=='__main__':
    main()
