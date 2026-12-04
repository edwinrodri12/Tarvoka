"""Verify isolated TARVOKA medic snapshots and browser evidence (not art approval)."""
import argparse
import hashlib
import json
import math
import re
import struct
import subprocess
import tarfile
import zipfile
import zlib
from pathlib import Path

from review_m01_evidence import png_size

VIEWS = {'desktop': (1280, 720), 'landscape-mobile': (844, 390)}
HEAD_VIEWS = {f'{name}-head': size for name,size in VIEWS.items()}
PARTS = {'pieces': 10, 'curved_helmet_parts': 2, 'forearm_parts': 2,
         'case_hardware': 2, 'sculpted_armor': 3, 'lower_armor': 6, 'knee_caps': 2}
EXTRA = {'load_harness': 75, 'case_protection': 76, 'shoulder_plates': 77, 'shoulder_rims': 78, 'sleeve_clearance': 79}
PAIRS = (('InfantrySculptFinishV2.gd', 'MedicStudioSculptReview.gd'),
         ('InfantryVariantsV4.gd', 'MedicStudioKitReview.gd'))


def need(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_digest(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as f:
        for block in iter(lambda: f.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def unique_object(items):
    result = {}
    for key, value in items:
        need(key not in result, f'duplicate JSON key: {key}')
        result[key] = value
    return result


def parse(data):
    return json.loads(data, object_pairs_hook=unique_object)


def number(value, low, high):
    return type(value) in (int, float) and math.isfinite(value) and low <= value <= high


def png_rows(data):
    """Yield exact validated RGB(A) scanlines with PNG filters undone."""
    width, height = png_size(data)
    bpp = 4 if data[25] == 6 else 3
    chunks, pos = [], 8
    while pos < len(data):
        n = struct.unpack_from('>I', data, pos)[0]
        if data[pos+4:pos+8] == b'IDAT':
            chunks.append(data[pos+8:pos+8+n])
        pos += n+12
    raw = zlib.decompress(b''.join(chunks))  # already bounded and validated by png_size
    stride = width*bpp
    prev = bytearray(stride)
    for y in range(height):
        start = y*(stride+1)
        kind = raw[start]
        row = bytearray(raw[start+1:start+1+stride])
        if kind == 1:
            for i in range(bpp, stride):
                row[i] = (row[i]+row[i-bpp]) & 255
        elif kind == 2:
            row = bytearray((a+b)&255 for a,b in zip(row,prev))
        elif kind in (3,4):
            for i in range(stride):
                a = row[i-bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i-bpp] if i >= bpp else 0
                if kind == 3:
                    v = (a+b)//2
                else:
                    p = a+b-c
                    pa,pb,pc = abs(p-a),abs(p-b),abs(p-c)
                    v = a if pa <= pb and pa <= pc else b if pb <= pc else c
                row[i] = (row[i]+v)&255
        yield row, bpp
        prev = row


def pixel_fractions(data, rect, decoded_hash=None):
    """Independently decode the validated RGB(A) PNG and sample its viewport.

    Unlike the browser gate this does not mask the HTML menu, so the caller
    compares fractions with a tolerance rather than reusing exact margins.
    """
    x0, y0, x1, y1 = rect
    bg = fg = total = 0
    for y, (row, bpp) in enumerate(png_rows(data)):
        if decoded_hash is not None:
            # Canonical opaque RGB, independent of compression and filters.
            if bpp == 3:
                decoded_hash.update(row)
            else:
                need(all(v == 255 for v in row[3::4]), 'transparent browser screenshot')
                rgb = bytearray(len(row)//4*3)
                rgb[0::3],rgb[1::3],rgb[2::3] = row[0::4],row[1::4],row[2::4]
                decoded_hash.update(rgb)
        if y0 <= y < y1 and (y-y0)%2 == 0:
            for x in range(x0,x1,2):
                i=x*bpp
                delta=abs(row[i]-20)+abs(row[i+1]-35)+abs(row[i+2]-45)
                bg += delta<=12
                fg += delta>40
                total += 1
    return bg/total, fg/total


def compare_snapshot(read_art, read_studio):
    """Permit only the explicit class/preload substitutions, not whitespace drift."""
    hashes = {}
    for i, (old, new) in enumerate(PAIRS):
        original = read_art(old)
        edits = [(b'class_name TarvokaInfantrySculptFinishV2', b'class_name TarvokaMedicStudioSculptReview')] if i == 0 else [
            (b'class_name TarvokaInfantryVariantsV4', b'class_name TarvokaMedicStudioKitReview'),
            (b'preload("res://scripts/ui/InfantrySculptFinishV2.gd")', b'preload("res://scripts/ui/MedicStudioSculptReview.gd")')]
        for a, b in edits:
            need(original.count(a) == 1, f'ambiguous source substitution: {old}')
            original = original.replace(a, b)
        actual = read_studio(new)
        need(actual == original, f'studio snapshot drift: {new}')
        hashes[('medic_preview_sculpt_sha256', 'medic_preview_kit_sha256')[i]] = digest(actual)
    return hashes


def snapshot(art_dir, studio_dir):
    return compare_snapshot(lambda name: (Path(art_dir)/name).read_bytes(),
                            lambda name: (Path(studio_dir)/name).read_bytes())


def git_snapshot(repo, art_commit, source_commit):
    need(all(re.fullmatch('[a-f0-9]{40}', sha) for sha in (art_commit, source_commit)), 'expected full commit SHAs')
    def read(sha, name):
        return subprocess.run(['git','-C',str(repo),'show',f'{sha}:scripts/ui/{name}'],
                              check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30).stdout
    return compare_snapshot(lambda name: read(art_commit, name), lambda name: read(source_commit, name))


def pages_archive(path, manifest):
    """Audit the actual root Pages package without extracting arbitrary TAR paths."""
    found = {}
    with zipfile.ZipFile(path) as z:
        need(z.namelist() == ['artifact.tar'], 'unexpected Pages archive entries')
        need(0 < z.getinfo('artifact.tar').file_size <= 1024**3, 'invalid Pages tar size')
        with z.open('artifact.tar') as f, tarfile.open(fileobj=f, mode='r|') as tar:
            for count, member in enumerate(tar, 1):
                need(count <= 10000, 'too many Pages entries')
                # Only the root package. Never match basenames in e.g. apc/.
                name = member.name.removeprefix('./')
                if name not in ('index.pck', 'studio-version.json'):
                    continue
                need(name not in found, f'duplicate root Pages member: {name}')
                limit = 512*1024**2 if name=='index.pck' else 64*1024
                need(member.isfile() and 0 < member.size <= limit, f'invalid root Pages member: {name}')
                with tar.extractfile(member) as data:
                    if name=='index.pck':
                        h=hashlib.sha256()
                        size=0
                        for block in iter(lambda: data.read(1024*1024), b''):
                            h.update(block); size+=len(block)
                        need(size==member.size, 'truncated root PCK')
                        found[name]={'sha256':h.hexdigest(),'bytes':size}
                    else:
                        found[name]=parse(data.read())
    need(set(found)=={'index.pck','studio-version.json'}, 'missing root Pages package or manifest')
    need(found['studio-version.json']==manifest, 'Pages manifest differs from browser evidence')
    need(found['index.pck']['sha256']==manifest['bundle_sha256'], 'root Pages bundle SHA-256 mismatch')
    return found['index.pck']


def evidence(path, revision, source_commit, art_commit, *, manifest=None, hashes=None, bundle=None):
    need(revision in ('V74', 'V75', 'V76', 'V77', 'V78', 'V79', 'V80', 'V81', 'V82', 'V83', 'V84', 'V85', 'V86', 'V87', 'V88', 'V91', 'V92', 'V93'), 'unsupported medical revision')
    need(all(re.fullmatch('[a-f0-9]{40}', x) for x in (source_commit, art_commit)), 'expected full commit SHAs')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        required = {f'medic-{view}.{ext}' for view in VIEWS for ext in ('json', 'png')}
        optional = {'check-medic.cjs', 'studio-version.json'}
        head_required = {f'medic-{view}.{ext}' for view in HEAD_VIEWS for ext in ('json','png')}
        need(len(names) == len(set(names)) and required <= set(names) <= required | optional | head_required, 'unexpected or missing archive entries')
        need(all(not i.is_dir() and i.file_size <= 16 * 1024 * 1024 for i in z.infolist()), 'invalid archive entry size/type')
        if 'studio-version.json' in names:
            own = parse(z.read('studio-version.json'))
            need(manifest is None or own == manifest, 'archive manifest differs from tested manifest')
            manifest = own
        need(isinstance(manifest, dict), 'missing tested manifest')
        for key, expected in [('medic_preview_revision', revision), ('source_commit', source_commit), ('medic_art_source_commit', art_commit)]:
            need(manifest.get(key) == expected, f'manifest mismatch: {key}')
        for key in ('medic_preview_sculpt_sha256', 'medic_preview_kit_sha256', 'bundle_sha256'):
            need(isinstance(manifest.get(key), str) and re.fullmatch('[a-f0-9]{64}', manifest[key]), f'invalid manifest hash: {key}')
        for key, expected in (hashes or {}).items():
            need(manifest.get(key) == expected, f'snapshot hash mismatch: {key}')
        if bundle is not None:
            need(file_digest(bundle) == manifest['bundle_sha256'], 'bundle SHA-256 mismatch')
        head_contract = manifest.get('medic_head_link')
        if revision in ('V92', 'V93'):
            need(type(head_contract) is int and head_contract == 1,
                 'missing or invalid mandatory medical head-link contract')
        else:
            need(head_contract is None, 'invalid medical head-link contract')
        expected_views = dict(VIEWS, **HEAD_VIEWS) if head_contract else VIEWS
        need((set(names) & head_required) == (head_required if head_contract else set()), 'missing or unversioned head-link evidence')
        views = {}
        camera_sizes = {}
        decoded_views = {}
        for name, size in expected_views.items():
            row = parse(z.read(f'medic-{name}.json'))
            need(row.get('name') == name and row.get('source_commit') == source_commit, f'stale receipt: {name}')
            need(row.get('errors') == [] and number(row.get('medicalLink'), 1, 100), f'browser error/missing link: {name}')
            m = row['medic']
            need(m.get('revision') == revision and m.get('role') == 'infantry_medic' and m.get('lod') == 13, f'wrong model: {name}')
            need(all(m.get(k) is True for k in ('review_only', 'native_viewport', 'protected_collar', 'panoramic_lens', 'fitted_optics')), f'wrong render mode: {name}')
            need(m.get('transparent_meshes') == [] and number(m.get('visible_meshes'), 100, 1000), f'invalid visible meshes: {name}')
            for k, v in PARTS.items():
                need(type(m.get(k)) is int and m[k] == v, f'geometry mismatch: {name}/{k}')
            for k, v in EXTRA.items():
                if int(revision[1:]) >= v:
                    need(type(m.get(k)) is int and m[k] == 4, f'geometry mismatch: {name}/{k}')
            if int(revision[1:]) >= 80:
                need(type(m.get('tucked_sleeves')) is int and m['tucked_sleeves'] == 2, f'geometry mismatch: {name}/tucked_sleeves')
            if int(revision[1:]) >= 81:
                need(type(m.get('continuous_seams')) is int and m['continuous_seams'] == 2, f'geometry mismatch: {name}/continuous_seams')
            if int(revision[1:]) >= 82:
                need(type(m.get('dorsal_badge')) is int and m['dorsal_badge'] == 1, f'geometry mismatch: {name}/dorsal_badge')
            if int(revision[1:]) >= 83:
                need(type(m.get('pack_closure')) is int and m['pack_closure'] == 1, f'geometry mismatch: {name}/pack_closure')
            if int(revision[1:]) >= 84:
                need(type(m.get('waist_bevel')) is int and m['waist_bevel'] == 2, f'geometry mismatch: {name}/waist_bevel')
            if int(revision[1:]) >= 85:
                need(type(m.get('strap_identifiers')) is int and m['strap_identifiers'] == 2, f'geometry mismatch: {name}/strap_identifiers')
            if int(revision[1:]) >= 86:
                need(type(m.get('front_plates')) is int and m['front_plates'] == 3, f'geometry mismatch: {name}/front_plates')
            if int(revision[1:]) >= 87:
                need(m.get('service_stance') is True, f'geometry mismatch: {name}/service_stance')
                need(m.get('service_lowered') is False, f'geometry mismatch: {name}/service_lowered')
            if int(revision[1:]) >= 88:
                need(m.get('service_attention') is True, f'geometry mismatch: {name}/service_attention')
                need(m.get('service_focused') is False, f'geometry mismatch: {name}/service_focused')
            if revision in ('V91', 'V92', 'V93'):
                for key, value in (('face_parts', 8), ('face_triangles', 720), ('face_optics', 4)):
                    need(type(m.get(key)) is int and m[key] == value, f'geometry mismatch: {name}/{key}')
            if revision in ('V92', 'V93'):
                need(type(m.get('ear_rings')) is int and m['ear_rings'] == 2, f'geometry mismatch: {name}/ear_rings')
                for key in ('jaw_integrated', 'smooth_helmet'):
                    need(m.get(key) is True, f'geometry mismatch: {name}/{key}')
            if revision == 'V93':
                need(type(m.get('legacy_clearance')) is int and m['legacy_clearance']==3, f'geometry mismatch: {name}/legacy_clearance')
            f, p = m['framing'], row['pixel_proof']
            head = name in HEAD_VIEWS
            need(f.get('focus') == ('helmet' if head else 'general') and f.get('zoom') == 1, f'wrong focus: {name}')
            if head_contract:
                need(type(row.get('headLink')) is int and row['headLink'] >= 1, f'missing head link: {name}')
                need(number(f.get('camera_size'), .01, 100), f'invalid native camera size: {name}')
                camera_sizes[name] = f['camera_size']
                if head:
                    need(f['camera_size'] < camera_sizes[name.removesuffix('-head')]*.65, f'head link did not magnify: {name}')
                    need(number(f.get('front_alignment'), .995, 1.00001), f'head link is not face-on: {name}')
            need(number(f.get('width_ratio'), 0, .83) and number(f.get('height_ratio'), 0, .79) and max(f['width_ratio'], f['height_ratio']) >= .74, f'bad framing: {name}')
            need(all(number(f.get(k), -.02, .02) for k in ('center_x_ratio', 'center_y_ratio')), f'off-center: {name}')
            image = z.read(f'medic-{name}.png')
            need(png_size(image) == size, f'wrong PNG dimensions: {name}')
            rect, margins = p['rect'], p['margins']
            need(len(rect) == 4 and all(type(v) is int for v in rect), f'invalid pixel rectangle: {name}')
            x0, y0, x1, y1 = rect
            need(0 <= x0 < x1 <= size[0] and 0 <= y0 < y1 <= size[1] and min(x1-x0, y1-y0) >= 160, f'pixel rectangle outside PNG: {name}')
            need(number(f.get('viewport_width'), x1-x0-2, x1-x0+2) and number(f.get('viewport_height'), y1-y0-2, y1-y0+2), f'viewport/PNG mismatch: {name}')
            margin_floor = 0 if head else .025
            need(len(margins) == 4 and all(number(v, margin_floor, .975) for v in margins) and margins[1]>=.025, f'clipped pixel receipt: {name}')
            need(margins[0]+margins[2] < 1 and number(p.get('height_ratio'), .30, 1) and abs(p['height_ratio']+margins[1]+margins[3]-1) <= 2/(y1-y0), f'inconsistent pixel margins: {name}')
            bg_floor = .10 if head else .35
            need(number(p.get('background_ratio'), bg_floor, 1) and number(p.get('foreground_ratio'), .008, 1) and p['background_ratio']+p['foreground_ratio'] <= 1.000001, f'invalid foreground receipt: {name}')
            decoded_hash = hashlib.sha256() if head_contract else None
            bg, fg = pixel_fractions(image, rect, decoded_hash)
            if decoded_hash is not None:
                decoded_views[name] = decoded_hash.hexdigest()
                if head:
                    need(decoded_views[name] != decoded_views[name.removesuffix('-head')], f'head link reused body pixels: {name}')
            need(bg >= bg_floor and fg >= .008 and abs(bg-p['background_ratio']) <= .03 and abs(fg-p['foreground_ratio']) <= .03, f'PNG pixels contradict receipt: {name}')
            if head:
                width,height=x1-x0,y1-y0
                cx,cy=.5+f['center_x_ratio'],.5-f['center_y_ratio']
                expected_roi=[max(x0,math.ceil(x0+width*(cx-f['width_ratio']*.5))),
                              max(y0,math.ceil(y0+height*(cy-f['height_ratio']*.5))),
                              min(x1,math.floor(x0+width*(cx+f['width_ratio']*.5))),
                              min(y1,math.floor(y0+height*cy))]
                roi=p.get('head_roi')
                need(isinstance(roi,list) and len(roi)==4 and all(type(v) is int for v in roi) and all(abs(x-y)<=1 for x,y in zip(roi,expected_roi)) and roi[2]-roi[0]>=40 and roi[3]-roi[1]>=40, f'wrong head pixel rectangle: {name}')
                _,head_fg=pixel_fractions(image,roi)
                need(number(p.get('head_foreground_ratio'),.12,1) and head_fg>=.12 and abs(head_fg-p['head_foreground_ratio'])<=.04, f'head pixels contradict receipt: {name}')
            else:
                need('head_roi' not in p and 'head_foreground_ratio' not in p, f'unexpected head proof: {name}')
            views[name] = {'png_sha256': digest(image), 'margins': margins, 'visible_meshes': m['visible_meshes'], 'decoded_background': bg, 'decoded_foreground': fg}
            if head_contract:
                views[name]['decoded_rgb_sha256'] = decoded_views[name]
        return {'manifest': manifest, 'views': views, 'snapshot_checked': hashes is not None, 'bundle_checked': bundle is not None}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('archive', type=Path)
    ap.add_argument('--revision', required=True)
    ap.add_argument('--source-commit', required=True)
    ap.add_argument('--art-commit', required=True)
    ap.add_argument('--public', type=Path, help='post-deploy archive, checked against pre-deploy manifest')
    ap.add_argument('--art-dir', type=Path)
    ap.add_argument('--studio-dir', type=Path)
    ap.add_argument('--git-repo', type=Path, help='local Git repo containing both exact commits; no checkout or fetch')
    package = ap.add_mutually_exclusive_group()
    package.add_argument('--bundle', type=Path)
    package.add_argument('--pages-archive', type=Path, help='original github-pages artifact ZIP containing artifact.tar')
    a = ap.parse_args()
    need(bool(a.art_dir) == bool(a.studio_dir), 'specify both source directories')
    need(not (a.git_repo and a.art_dir), 'choose Git refs or source directories')
    hashes = git_snapshot(a.git_repo, a.art_commit, a.source_commit) if a.git_repo else snapshot(a.art_dir, a.studio_dir) if a.art_dir else None
    args = (a.revision, a.source_commit, a.art_commit)
    result = evidence(a.archive, *args, hashes=hashes, bundle=a.bundle)
    if a.pages_archive:
        result['root_pages_package'] = pages_archive(a.pages_archive, result['manifest'])
        result['bundle_checked'] = True
    if a.public:
        result['public'] = evidence(a.public, *args, manifest=result['manifest'], hashes=hashes, bundle=a.bundle)['views']
    print(json.dumps(result, indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
