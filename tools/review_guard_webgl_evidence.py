#!/usr/bin/env python3
"""Independently audit decoded Guard WebGL evidence; legacy mode is diagnostic only."""
import argparse
import hashlib
import io
import json
import math
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

CASES = {
    'hero': ('?unidad=g01', 1280, 720, False, False),
    'invalid': ('?unidad=g01&arte=unknown', 1280, 720, False, False),
    'desktop': ('?unidad=g01&arte=agarre', 1280, 720, True, False),
    'mobile': ('?unidad=guardia&arte=agarre', 844, 390, True, False),
    'finish': ('?unidad=g01&arte=acabado', 1280, 720, True, True),
    'mobile-finish': ('?unidad=guardia&arte=acabado', 844, 390, True, True),
}
DETAIL_CASES = {
    'detail': ('?unidad=g01&arte=detalle', 1280, 720, True, True),
    'mobile-detail': ('?unidad=guardia&arte=detalle', 844, 390, True, True),
}
TRIM_CASES = {
    'trim': ('?unidad=g01&arte=insignia', 1280, 720, True, True),
    'mobile-trim': ('?unidad=guardia&arte=insignia', 844, 390, True, True),
}
ARMOR_CASES = {
    'armor': ('?unidad=g01&arte=armadura', 1280, 720, True, True),
    'mobile-armor': ('?unidad=guardia&arte=armadura', 844, 390, True, True),
}
FACE_CASES = {
    'face': ('?unidad=g01&arte=proteccion', 1280, 720, True, True),
    'mobile-face': ('?unidad=guardia&arte=proteccion', 844, 390, True, True),
}
FIELDS = {'helper_sha256':'guard_grip_sha256', 'studio_sha256':'guard_studio_sha256',
          'studio_source_sha256':'guard_studio_source_sha256', 'shoulder_sha256':'guard_shoulder_sha256'}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def number(value):
    return type(value) in (int, float) and math.isfinite(value)


def valid_hash(value, size=64):
    return isinstance(value, str) and re.fullmatch(r'[0-9a-f]{%d}' % size, value) is not None


def load_files(source, names):
    expected = set(names)
    allowed = expected | {'independent-audit.json'}
    if source.is_dir():
        entries = {p.name for p in source.iterdir() if p.is_file()}
        require(expected <= entries <= allowed, 'missing or unexpected evidence files')
        files = {n: (source/n).read_bytes() for n in expected}
        archive_hash = None
    else:
        with zipfile.ZipFile(source) as z:
            entries = z.namelist()
            require(len(entries)==len(set(entries)) and expected <= set(entries) <= allowed, 'missing, duplicate or unexpected ZIP entries')
            require(all(0 < i.file_size <= 16*1024*1024 for i in z.infolist()), 'invalid ZIP entry size')
            require(z.testzip() is None, 'bad ZIP CRC')
            files = {n:z.read(n) for n in expected}
        archive_hash = digest(source.read_bytes())
    require(all(0 < len(b) <= 16*1024*1024 for b in files.values()), 'invalid evidence size')
    return files, archive_hash


def projected_rect(info, nav, width, height):
    f = info.get('framing', {})
    require(f.get('inspection') is True and f.get('zoom') == 1, 'inspection frame not selected')
    keys = ('width_ratio','height_ratio','center_x_ratio','center_y_ratio','camera_size','viewport_width','viewport_height')
    require(all(number(f.get(k)) for k in keys), 'invalid actual frame values')
    w,h,x,y = (f[k] for k in keys[:4])
    require(.12 < w <= .90 and .45 <= h <= .86 and abs(x)+w/2 <= .47 and abs(y)+h/2 <= .47, 'unreadable or clipped actual model')
    require(f['camera_size'] > 0 and f['viewport_width'] > 0 and f['viewport_height'] > 0, 'invalid camera or viewport')
    box=f.get('holder_normalized',[])
    require(len(box)==4 and all(number(v) for v in box), 'invalid holder')
    x0,y0,x1,y1=box
    require(0<=x0<x1<=1.001 and 0<=y0<y1<=1.001, 'holder outside canvas')
    model=(width*(x0+(.5+x-w/2)*(x1-x0)), height*(y0+(.5-y-h/2)*(y1-y0)),
           width*(x0+(.5+x+w/2)*(x1-x0)), height*(y0+(.5-y+h/2)*(y1-y0)))
    b=nav['summary']; a,c=b['x'],b['y']
    require(a+b['width']<=model[0] or a>=model[2] or c+b['height']<=model[1] or c>=model[3], 'navigation overlaps actual model')
    return model


def navigation(row, width, height, extended=False, scoped=False):
    nav=row.get('nav')
    require(isinstance(nav,dict) and nav.get('closed') is True and nav.get('old_visible')==0, 'navigation is not collapsed')
    links=nav.get('links',[])
    require(isinstance(links,list) and all(isinstance(x,str) for x in links) and len(links)==len(set(links)) and {'batalla/','batalla-g09/','apc/'}.issubset(links), 'lost or repeated Studio links')
    if extended:
        badge=nav.get('badge',{})
        require(badge.get('hidden') is True and badge.get('compact_hidden') is True, 'old build links still overlay Guard')
        more=badge.get('links',[])
        require(isinstance(more,list) and all(isinstance(x,str) for x in more) and len(more)>=2 and 'studio-version.json' in more and set(more).issubset(links), 'missing build badge destinations')
        require(isinstance(badge.get('label'),str) and len(badge['label'])>=12, 'missing build identity label')
    if scoped:
        proof=nav.get('scope',{})
        require(proof.get('cleared') is True and proof.get('sniper_links')==1 and proof.get('restored') is True, 'specialist navigation scope regression')
    b=nav.get('summary',{})
    require(all(number(b.get(k)) for k in ('x','y','width','height')), 'invalid navigation geometry')
    require(b['x']>=0 and b['y']>=0 and b['width']>0 and b['height']>=44 and b['x']+b['width']<=width and b['y']+b['height']<=height, 'invalid navigation hit target')
    return nav


def count_difference(a,b,rect=None):
    diff=ImageChops.difference(a,b)
    if rect:
        diff=diff.crop(tuple(round(v) for v in rect))
    r,g,b=diff.split(); return diff.width*diff.height-ImageChops.lighter(ImageChops.lighter(r,g),b).histogram()[0]


# The shared publisher always exposes these routes, independent of the selected
# role. Optional units are required whenever the exact manifest advertises them.
SCOPED_REQUIRED_LINKS = frozenset({
    'batalla/', 'batalla-g09/', 'apc/', '?unidad=g16', '?unidad=a01',
    '?unidad=a02', '?unidad=destroyer', '?unidad=patrol',
    '?unidad=medico', '?unidad=medico&vista=casco', '?unidad=logistico',
    '?unidad=francotirador', 'studio-version.json',
})
SCOPED_OPTIONAL_LINKS = {
    'm07': '?unidad=m07', 'm03': '?unidad=m03', 'a07': '?unidad=a07',
    'a08': '?unidad=a08', 'logistic_v95_revision': '?unidad=logistico&arte=v95',
}


NAVAL_OPTIONAL_LINKS = {'m08_revision':'?unidad=m08', 'm04_revision':'?unidad=m04', 'm02_revision':'?unidad=m02', 'm06_revision':'?unidad=m06'}
NAVAL_SCOPE_ALIASES = {'m08_revision':('m08','usv'), 'm04_revision':('m04','frigate','fragata')}


def audit_scope_matrix(manifest, matrix):
    aliases = ('francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia')
    for key, extra in NAVAL_SCOPE_ALIASES.items():
        if key in manifest:
            require(isinstance(manifest[key],str) and bool(manifest[key]), 'invalid naval scope capability')
            aliases += extra
    if 'a06' in manifest:
        require(isinstance(manifest['a06'],str) and bool(manifest['a06'].strip()), 'invalid A06 scope capability')
        aliases += ('a06','transport_heli','helicoptero_transporte')
    expected = {(alias,w,h) for alias in aliases for w,h in ((1280,720),(844,390))}
    require(isinstance(matrix,list) and len(matrix)==len(expected) and all(isinstance(x,dict) for x in matrix),'incomplete navigation scope matrix')
    require({(x.get('alias'),x.get('width'),x.get('height')) for x in matrix}==expected and all(x.get('sniper_links')==1 and x.get('roundtrips')==2 and type(x.get('destinations')) is int and x['destinations']>=3 for x in matrix),'invalid navigation scope matrix')


def audit_scope_destinations(manifest, matrix, rows):
    # Cross-check all exact manifest-enabled HTML role/device probes against the actual
    # WebGL captures. A self-consistent but truncated catalogue must also fail.
    required = SCOPED_REQUIRED_LINKS | {
        href for key, href in (SCOPED_OPTIONAL_LINKS | NAVAL_OPTIONAL_LINKS).items() if key in manifest
    }
    if 'a06' in manifest:
        required |= {'?unidad=a06'}
    reference = None
    for row in rows:
        links = row['nav']['links']
        require(all(link.strip() and link == link.strip() for link in links),
                'empty or malformed navigation destination')
        actual = set(links)
        require(required <= actual, 'missing required shared Studio destination')
        if reference is None:
            reference = actual
        require(actual == reference, 'navigation destinations differ across actual WebGL views')
    require(reference is not None and all(
        type(item.get('destinations')) is int and item['destinations'] == len(reference)
        for item in matrix
    ), 'navigation scope counts do not match actual WebGL destinations')


def audit(source, commit, bundle=None, legacy=False):
    require(valid_hash(commit,40),'invalid expected commit')
    cases={n:v for n,v in CASES.items() if not legacy or n!='mobile-finish'}
    # Read the manifest to choose exact coverage, then validate the entire archive.
    if source.is_dir():
        preview=json.loads((source/'studio-version.json').read_bytes())
    else:
        with zipfile.ZipFile(source) as z:
            require(z.getinfo('studio-version.json').file_size<=16*1024*1024,'manifest too large')
            preview=json.loads(z.read('studio-version.json'))
    detail_enabled='guard_boot_sha256' in preview
    require(not (legacy and detail_enabled),'legacy mode cannot omit detail routes')
    if detail_enabled: cases.update(DETAIL_CASES)
    trim_enabled='guard_trim_sha256' in preview
    require(not trim_enabled or detail_enabled,'trim requires boot provenance')
    if trim_enabled: cases.update(TRIM_CASES)
    armor_enabled='guard_armor_sha256' in preview
    require(not armor_enabled or trim_enabled,'armor requires trim provenance')
    if armor_enabled: cases.update(ARMOR_CASES)
    pack_enabled='guard_pack_sha256' in preview
    require(not pack_enabled or armor_enabled,'pack requires armor provenance')
    face_enabled='guard_face_sha256' in preview
    require(not face_enabled or pack_enabled,'face requires pack provenance')
    if face_enabled: cases.update(FACE_CASES)
    files,archive_hash=load_files(source, ['report.json','studio-version.json']+[n+'.png' for n in cases])
    manifest=json.loads(files['studio-version.json']); report=json.loads(files['report.json'])
    require(manifest.get('source_commit')==report.get('source_commit')==commit,'wrong source commit')
    fields=dict(FIELDS)
    if not legacy: fields['navigation_sha256']='guard_navigation_sha256'
    if detail_enabled: fields['boot_sha256']='guard_boot_sha256'
    if trim_enabled: fields['trim_sha256']='guard_trim_sha256'
    if armor_enabled: fields['armor_sha256']='guard_armor_sha256'
    if pack_enabled: fields['pack_sha256']='guard_pack_sha256'
    if face_enabled: fields['face_sha256']='guard_face_sha256'
    for a,b in fields.items():
        require(valid_hash(report.get(a)) and report[a]==manifest.get(b),'source proof mismatch: '+a)
    require(valid_hash(manifest.get('bundle_sha256')),'invalid bundle hash')
    if bundle is not None: require(digest(bundle.read_bytes())==manifest['bundle_sha256'],'actual bundle mismatch')
    if manifest.get('guard_navigation_version')==3:
        matrix=report.get('scope_matrix',[])
        audit_scope_matrix(manifest, matrix)
    rows=report.get('rows',[])
    require(isinstance(rows,list) and len(rows)==len(cases) and {r.get('name') for r in rows}==set(cases),'incorrect case coverage')
    images={}; projected={}; summaries={}
    for row in rows:
        name=row['name']; query,width,height,physical,finish=cases[name]
        info=row.get('info',{}); canvas=row.get('canvas',{})
        face=name in FACE_CASES
        face_info=info.get('face_finish',{})
        require(bool(face_info)==face,'wrong face finish state')
        if face:
            parts=face_info.get('parts',[])
            expected={'V2_BordeFrontalCasco':44,'V2_VisorOpacoPBR':44,'V2_OrejeraMoldeada_-1':160,'V2_OrejeraMoldeada_1':160}
            require(isinstance(parts,list) and len(parts)==4 and {x.get('name') for x in parts}==set(expected) and all(x.get('triangles')==expected[x['name']] and x.get('visible') is True and x.get('opaque') is True for x in parts),'wrong actual facial protection')
        armor=name in ARMOR_CASES or face
        pack=armor and pack_enabled
        pack_info=info.get('pack_finish',{})
        require(bool(pack_info)==pack,'wrong pack finish state')
        if pack:
            require(pack_info.get('panel_triangles')==176 and pack_info.get('clasp_triangles')==56 and all(pack_info.get(k) is True for k in ('panel_visible','clasp_visible','legacy_hidden','same_material','opaque')),'wrong actual pack finish')
        trim=name in TRIM_CASES or armor
        armor_info=info.get('armor_finish',{})
        require(bool(armor_info)==armor,'wrong armor finish state')
        if armor:
            parts=armor_info.get('parts',[])
            require(isinstance(parts,list) and len(parts)==4 and {x.get('name') for x in parts}=={f'{key}_{side}' for key in ('Hombrera','V3_IdentidadRodillaMapa') for side in (-1,1)} and all(x.get('triangles')==44 and x.get('visible') is True and x.get('opaque') is True for x in parts),'wrong actual molded armor')
        detail=name in DETAIL_CASES or trim
        trim_info=info.get('helmet_trim',{})
        require(bool(trim_info)==trim,'wrong helmet trim state')
        if trim:
            require(trim_info.get('triangles')==176 and all(trim_info.get(k) is True for k in ('visible','legacy_hidden','same_material','opaque')),'wrong actual helmet trim')
        boot=info.get('boot_finish',{})
        require(bool(boot)==detail,'wrong boot detail state')
        if detail:
            require(all(number(boot.get(k)) and abs(boot[k]-v)<1e-5 for k,v in [('helmet_roughness',.7),('helmet_metallic',.06),('helmet_specular',.3)]),'incorrect actual helmet material')
            soles=boot.get('soles',[])
            require(len(soles)==2 and {x.get('side') for x in soles}=={-1,1} and all(x.get('visible') is True and x.get('triangles')==64 and number(x.get('bottom')) and abs(x['bottom']+.0375)<1e-5 for x in soles),'incorrect actual sole geometry')
        require(row.get('query')==query and row.get('errors')==[] and info.get('role')=='line','wrong route or errors: '+name)
        require(info.get('physical') is physical and info.get('curved_shoulders') is finish and info.get('seated_damage') is physical and info.get('lod')==(8 if physical else 13) and info.get('damage_stage')==0 and info.get('transparent_surfaces')==0,'wrong native model: '+name)
        contacts=info.get('contacts',[])
        if physical:
            require(info.get('visible_meshes')==(68 if pack else 69 if trim else 70 if finish else 72) and info.get('visible_triangles')==(5508 if face else 5700 if pack else 5576 if armor else 5448 if trim else 5332 if detail else 5228 if finish else 5180),'wrong physical geometry')
            require(len(contacts)==2 and {c.get('side') for c in contacts}=={-1,1},'missing two contacts')
            for c in contacts:
                require(c.get('inside_grip') is True and c.get('visible') is True and all(number(c.get(k)) and 0<=c[k]<1e-5 for k in ('palm_error','wrist_error','elbow_error')),'invalid physical contact')
        else:
            require(contacts==[] and info.get('visible_meshes',0)>20 and info.get('visible_triangles',0)>1000,'wrong original hero')
        if not legacy:
            version=manifest.get('guard_navigation_version')
            require(version in (None,2,3),'unknown Guard navigation version')
            nav=navigation(row,width,height,version in (2,3),version==3 and physical)
            if version in (2,3):
                require(commit[:12] in nav['badge']['label'], 'wrong build identity label')
            if physical: projected[name]=projected_rect(info,nav,width,height)
        data=files[name+'.png']
        with Image.open(io.BytesIO(data)) as raw:
            require(raw.format=='PNG' and raw.size==(width,height),'wrong PNG format or size')
            raw.load(); rgba=raw.convert('RGBA')
        require(rgba.getchannel('A').getextrema()==(255,255),'transparent framebuffer')
        rgb=rgba.convert('RGB'); colors={(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (rgb.getpixel((x,y)) for y in range(0,height,5) for x in range(0,width,5))}
        require(len(colors)>=32 and canvas=={'width':width,'height':height,'colors':len(colors)},'blank or falsified decoded canvas')
        images[name]=rgb; summaries[name]={'png_sha256':digest(data),'rgb_sha256':digest(rgb.tobytes()),'colors':len(colors)}
    if not legacy and manifest.get('guard_navigation_version') == 3:
        audit_scope_destinations(manifest, matrix, rows)
    require(count_difference(images['hero'],images['invalid'])==0,'invalid route changed original hero')
    require(count_difference(images['hero'],images['desktop'])>0,'physical route did not alter real raster')
    changed={}
    for a,b in [('desktop','finish')]+([] if legacy else [('mobile','mobile-finish')])+([('finish','detail'),('mobile-finish','mobile-detail')] if detail_enabled else [])+([('detail','trim'),('mobile-detail','mobile-trim')] if trim_enabled else [])+([('trim','armor'),('mobile-trim','mobile-armor')] if armor_enabled else [])+([('armor','face'),('mobile-armor','mobile-face')] if face_enabled else []):
        rect=None
        if not legacy:
            ra,rb=projected[a],projected[b]; rect=(min(ra[0],rb[0]),min(ra[1],rb[1]),max(ra[2],rb[2]),max(ra[3],rb[3]))
        count=count_difference(images[a],images[b],rect)
        require(count>0,'no decoded model raster change: '+a+' / '+b); changed[a+' / '+b]=count
    return {'source_commit':commit,'archive_sha256':archive_hash,'bundle_sha256':manifest['bundle_sha256'],'bundle_checked':bundle is not None,'strict_frame_gate':not legacy and bundle is not None,'legacy_diagnostic':legacy,'views':summaries,'changed_pixels':changed}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('evidence',type=Path); parser.add_argument('--commit',required=True); parser.add_argument('--bundle',type=Path)
    parser.add_argument('--legacy-diagnostic',action='store_true'); parser.add_argument('--out',type=Path)
    args=parser.parse_args(); result=audit(args.evidence,args.commit,args.bundle,args.legacy_diagnostic)
    output=json.dumps(result,indent=2)+'\n'
    if args.out: args.out.write_text(output,encoding='utf-8')
    print(output,end='')

if __name__=='__main__': main()
