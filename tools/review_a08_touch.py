"""Verify archived A08 mobile touch evidence independently of the browser runner."""
import argparse
import hashlib
import io
import json
import re
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageChops

BASE = {'initial', 'initial-repeat', 'flight-0', 'flight-1', 'flight-2', 'flight-restored', 'scrolled'}
EXT = {'lod6', 'lod8', 'lod13', 'damage-menu', 'damage4', 'damage4-lod8', 'restored-lod8', 'restored-lod13'}
AREA = (8, 42, 522, 382)
SIDEBAR = (538, 4, 832, 386)
ACTIONS = {'a08_move', 'a08_attack', 'a08_impact', 'a08_lod6', 'a08_lod8', 'a08_lod13', 'damage_4', 'stop'}


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def unique_json(data):
    def pairs(items):
        out = {}
        for k, v in items:
            need(k not in out, 'Duplicate JSON key: ' + k)
            out[k] = v
        return out
    return json.loads(data, object_pairs_hook=pairs, parse_constant=lambda x: need(False, 'Nonfinite JSON: ' + x))


def delta(a, b, region=AREA):
    channels = ImageChops.difference(a.crop(region), b.crop(region)).split()
    maximum = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    return sum(maximum.histogram()[19:])


def thumb(im):
    ys = []
    for y in range(390):
        r, g, b = im.getpixel((840, y))
        if 95 <= r <= 160 and abs(r-g) < 8 and abs(r-b) < 8:
            ys.append(y)
    need(len(ys) > 40, 'Missing scrollbar thumb')
    return dict(top=ys[0], bottom=ys[-1], count=len(ys))


def receipt(row, revision, lod, stage):
    need(row.get('role') == 'bomber' and row.get('revision') == revision and row.get('same_selector') is True, 'Wrong native model')
    need(row.get('lod') == lod and row.get('stage') == stage and row.get('transparent') == 0 and row.get('factions') == 8 and row.get('damage_states') == 5, 'Wrong native LOD/damage receipt')
    need(type(row.get('triangles')) is int and row['triangles'] > 0 and type(row.get('visible_meshes')) is int and row['visible_meshes'] > 0, 'Invalid geometry receipt')
    need(ACTIONS <= set(row.get('actions', [])), 'Missing native actions')


def events_ok(events, extended):
    groups, active = [], None
    for e in events:
        need(e.get('trusted') is True and e.get('target') == 'CANVAS', 'Untrusted or non-canvas touch event')
        x, y, kind = e.get('x'), e.get('y'), e.get('type')
        need(type(x) is int and type(y) is int and 0 <= x < 844 and 0 <= y < 390, 'Touch outside mobile viewport')
        if kind == 'touchstart':
            need(active is None, 'Overlapping touch sequences')
            active = [e]
        elif kind in ('touchmove', 'touchend'):
            need(active is not None, 'Touch without start')
            active.append(e)
            if kind == 'touchend':
                groups.append(active)
                active = None
        else:
            raise ValueError('Unexpected touch event')
    need(active is None and len(groups) == (10 if extended else 2), 'Wrong touch sequence count')
    need(len(groups[0]) == 2 and [(e['x'], e['y']) for e in groups[0]] == [(680,362)]*2, 'Missing flight tap')
    drag_indices = [1,5] if extended else [1]
    for i in drag_indices:
        group = groups[i]
        need(len(group) >= 3 and all(e['x'] == 840 for e in group) and group[-1]['y'] > group[0]['y'], 'Missing downward scrollbar drag')
    for i, group in enumerate(groups):
        if i not in drag_indices:
            need(len(group) == 2 and group[0]['x'] == 680 and group[-1]['x'] == 680 and group[0]['y'] == group[-1]['y'], 'Invalid control tap')
    return groups


REVIEW_MODES = {
    '': ('', 0, (83,3656), {}),
    'structural': ('revision-estructural',476,(100,4132),{'a08_optional_review':'structural-v1'}),
    'cockpit': ('revision-cabina',916,(106,4572),{'a08_optional_review':'structural-v1','a08_cockpit_review':'conformal-v1'}),
    'exhaust': ('revision-motores',1164,(110,4820),{'a08_optional_review':'structural-v1','a08_cockpit_review':'conformal-v1','a08_exhaust_review':'conformal-v1'}),
    'neutral': ('revision-paneles',1164,(110,4820),{'a08_optional_review':'structural-v1','a08_cockpit_review':'conformal-v1','a08_exhaust_review':'conformal-v1','a08_neutral_review':'neutral-v1'}),
    'wing': ('revision-alas',1332,(116,4988),{'a08_optional_review':'structural-v1','a08_cockpit_review':'conformal-v1','a08_exhaust_review':'conformal-v1','a08_neutral_review':'neutral-v1','a08_wing_review':'wing-v1'}),
}


def review_state(row, mode, lod, stage, manifest):
    key, extra, topology, capabilities = REVIEW_MODES[mode]
    need(all(manifest.get(k)==v for k,v in capabilities.items()), 'Missing review capability')
    if mode:
        need(row.get('review')==mode and row.get('review_active') is (lod==13)
             and type(row.get('review_extra_triangles')) is int
             and row['review_extra_triangles']==(extra if lod==13 else 0), 'Wrong optional review state')
    else:
        need(not any(k.startswith('review') for k in row), 'Unexpected optional review state')
    if manifest.get('a08_optional_review')=='structural-v1' and stage==0:
        expected={6:(37,1412),8:(46,2016),13:topology}[lod]
        need((row['visible_meshes'],row['triangles'])==expected, 'Wrong exact review topology')


def audit(path, source, model, bundle, revision, extended=False, finish=None, public=False, require_loaded=False, review='', archive_loaded=False):
    need(review in REVIEW_MODES and (not review or extended), 'Invalid independent review mode')
    need(not archive_loaded or not public, 'Archive loader proof requires local mode')
    need(not require_loaded or public, 'Loaded package proof requires public mode')
    for value, size in ((source,40),(model,64),(bundle,64)):
        need(re.fullmatch('[0-9a-f]{'+str(size)+'}',value), 'Invalid independent identity')
    need(re.fullmatch(r'[0-9]+(?:\.[0-9]+)+',revision), 'Invalid revision')
    modern = tuple(map(int, revision.split('.'))) >= (1, 10, 3)
    need(bool(re.fullmatch('[0-9a-f]{64}', finish or '')) if modern else finish is None, 'Missing or unexpected independent finish identity')
    expected = BASE | (EXT if extended else set())
    need(Path(path).stat().st_size <= 32_000_000, 'Oversized evidence archive')
    with ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and set(names) in ([{n+'.png' for n in expected}|{'report.json',log} for log in ('pointer.log','touch.log')]), 'Wrong ZIP inventory')
        need(all(i.file_size <= 4_000_000 for i in z.infolist()) and z.testzip() is None, 'Invalid ZIP CRC or size')
        r = unique_json(z.read('report.json'))
        m = r['manifest']
        need((r['source'],r['model'],r['revision']) == (source,model,revision), 'Wrong reviewed source')
        need((m['source_commit'],m['a08_source_sha256'],m['bundle_sha256'],m['a08']) == (source,model,bundle,'V'+revision+' EN REVISION'), 'Wrong package identity')
        need((m.get('a08_finish_source_sha256') == finish and r.get('finish') == finish) if modern else ('a08_finish_source_sha256' not in m and 'finish' not in r), 'Wrong inspection finish identity')
        need(r.get('review','')==review and (not review or m.get('a08_optional_review')=='structural-v1'),
             'Wrong independently requested review')
        need(all(m.get(k)==v for k,v in REVIEW_MODES[review][3].items()),'Missing review capability')
        if archive_loaded:
            loaded=r.get('archiveLoaded')
            need(isinstance(loaded,dict) and set(loaded)=={'url','sha256','bytes'},'Missing archive-loaded package proof')
            need(loaded['url'] in ('http://127.0.0.1:8129/index.pck','http://127.0.0.1:8129/index.pck?rev='+source) and loaded['sha256']==bundle and type(loaded['bytes']) is int and 0<loaded['bytes']<=128*1024*1024,'Wrong archive-loaded package identity')
        if public:
            base = 'https://edwinrodri12.github.io/Tarvoka/'
            proof = r.get('publicProof')
            expected_proof = dict(page=base+'?unidad=bombardero&rev='+source+('&arte='+REVIEW_MODES[review][0] if review else ''),
                                  pck_url=base+'index.pck?rev='+source,
                                  before=bundle, after=bundle)
            need(isinstance(proof,dict), 'Wrong public origin or package proof')
            need({k:v for k,v in proof.items() if k!='loaded'} == expected_proof, 'Wrong public origin or package proof')
            if require_loaded or 'loaded' in proof:
                loaded=proof.get('loaded')
                need(isinstance(loaded,dict) and set(loaded)=={'url','sha256','bytes'}, 'Missing or invalid browser-loaded package proof')
                need(loaded['url'] in (base+'index.pck',expected_proof['pck_url']) and loaded['sha256']==bundle
                     and type(loaded['bytes']) is int and 0<loaded['bytes']<=128*1024*1024,
                     'Wrong browser-loaded package identity')
        else:
            need('publicProof' not in r, 'Public proof requires explicit independent public audit')
        need(r['errors'] == [] and r['modelArea'] == dict(x=8,y=42,w=514,h=340), 'Browser errors or wrong model area')
        need(set(r['hashes']) == expected, 'Wrong screenshot inventory')
        frames = {}
        for n in sorted(expected):
            data = z.read(n+'.png')
            need(digest(data) == r['hashes'][n], 'Screenshot hash mismatch: '+n)
            with Image.open(io.BytesIO(data)) as im:
                need(im.format == 'PNG' and im.size == (844,390), 'Wrong screenshot dimensions')
                im.verify()
            with Image.open(io.BytesIO(data)) as im:
                frames[n] = im.convert('RGB')
    receipt(r['receipt'],revision,13,0)
    review_state(r['receipt'],review,13,0,m)
    initial = frames['initial']
    noise = delta(initial,frames['initial-repeat'])
    motion = [delta(initial,frames['flight-'+str(i)]) for i in range(3)]
    restoration = delta(initial,frames['flight-restored'])
    side = delta(frames['flight-restored'],frames['scrolled'],SIDEBAR)
    first,moved = thumb(initial),thumb(frames['scrolled'])
    need((noise,motion,restoration,side,first,moved) == (r['initialNoise'],r['motion'],r['restoration'],r['sidebarDelta'],r['first'],r['moved']), 'Pixel/scroll receipt mismatch')
    need(noise<=100 and max(motion)>500 and restoration<=100 and first['top']<=5 and moved['top']>first['top']+20 and side>500 and delta(frames['flight-restored'],frames['scrolled'])<=100, 'Flight/scroll thresholds not met')
    groups = events_ok(r['events'],extended)
    result = dict(source=source,revision=revision,model=model,bundle=bundle,frames=len(frames),touch_sequences=len(groups),trusted_events=len(r['events']),motion=motion,restoration=restoration,scroll=moved['top']-first['top'],extended=extended)
    if modern:
        result['finish'] = finish
    if review: result['review']=review
    if archive_loaded: result['archiveLoaded']=r['archiveLoaded']
    if public:
        result['public'] = r['publicProof']
    if extended:
        rows=r['lodReceipts']
        need(set(rows)=={'lod6','lod8','lod13','destroyed13','destroyed8','restored8','restored13'}, 'Wrong extended native receipts')
        for key,lod,stage in [('lod6',6,0),('lod8',8,0),('lod13',13,0),('destroyed13',13,4),('destroyed8',8,4),('restored8',8,0),('restored13',13,0)]:
            receipt(rows[key],revision,lod,stage)
            review_state(rows[key],review,lod,stage,m)
        need(rows['lod6']['triangles']<rows['lod8']['triangles']<rows['lod13']['triangles']==r['receipt']['triangles']==rows['restored13']['triangles'], 'Wrong LOD budget')
        for lod in (8,13):
            restored, original = rows['restored'+str(lod)], rows['lod'+str(lod)]
            need(restored['triangles']==original['triangles'] and restored['visible_meshes']==original['visible_meshes'], f'Restored LOD{lod} geometry mismatch')
            for key in ('width_ratio','height_ratio'):
                values = (restored.get(key),original.get(key))
                need(all(type(v) in (int,float) and 0<v<=1 for v in values) and abs(values[0]-values[1])<=0.001, f'Restored LOD{lod} camera mismatch')
        diffs={a+' -> '+b:delta(frames[a],frames[b]) for a,b in [('scrolled','lod6'),('lod6','lod8'),('lod8','lod13')]}
        deeper=thumb(frames['damage-menu'])
        shift=int(0.5+(deeper['top']-moved['top'])*270/(moved['top']-first['top']))
        damage=delta(frames['lod13'],frames['damage4'])
        restore=delta(frames['lod13'],frames['restored-lod13'])
        restore8=delta(frames['lod8'],frames['restored-lod8'])
        need((diffs,deeper,shift,damage,restore,restore8)==(r['lodDeltas'],r['deeper'],r['shift'],r['damageDelta'],r['damageRestore'],r['damageRestore8']), 'Extended pixel receipt mismatch')
        need(min(diffs.values())>100 and damage>1000 and delta(frames['lod8'],frames['damage4-lod8'])>1000 and restore<=100 and restore8<=100, 'Extended damage/LOD thresholds not met')
        ys=[233,280,327,562-shift,280-shift,374-shift,327-shift]
        need([groups[i][0]['y'] for i in (2,3,4,6,7,8,9)]==ys, 'Wrong touch control positions')
        result.update(lod_deltas=diffs,damage_delta=damage,damage_restore=restore,damage_restore8=restore8)
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    for key in ('source','model','bundle','revision'):
        p.add_argument('--'+key,required=True)
    p.add_argument('--extended',action='store_true')
    p.add_argument('--finish',help='Independent exact inspection module SHA-256 for V1.10.3 or later')
    p.add_argument('--public',action='store_true',help='Require exact public Studio origin and matching pre/post PCK')
    p.add_argument('--require-loaded',action='store_true',help='Require actual Chromium native loader response receipt')
    p.add_argument('--review',choices=[k for k in REVIEW_MODES if k],default='',help='Require explicit optional inspection review')
    p.add_argument('--archive-loaded',action='store_true',help='Require exact browser-loaded local archived PCK')
    p.add_argument('--out',type=Path)
    args=p.parse_args()
    result=audit(args.archive,args.source,args.model,args.bundle,args.revision,args.extended,args.finish,args.public,args.require_loaded,args.review,args.archive_loaded)
    if args.out:
        args.out.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS A08 INDEPENDENT TOUCH ARCHIVE',json.dumps(result))


if __name__=='__main__':
    main()
