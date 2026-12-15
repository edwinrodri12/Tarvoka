#!/usr/bin/env python3
"""Verify actual corrected native/atlas archive contents, not just CI success.
No physical-device, visual-quality or production approval is inferred.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import zipfile
from PIL import Image

SOURCE = 'c66784256f4c1a40242d7b0d85de4b06d65f686c'
TREE = '148fc63eb0f0bab6de6d8b7f90761ee02b06caaa'
NATIVE = 'a008ba767a2cb74dafe67d9122537b9ae8d3e50e'
ATLAS = 'fe9cac1f757515ac762057a82db0961fa5295824'
SUITES = set('''test_a03_loitering_art_v1 test_audio_settings_safe_area_composition
 test_sfx_unified_actual_main test_sfx_baked_bank test_sfx_foundation_v1
 test_sfx_mix_headroom test_sfx_live_battle test_sfx_m02_tactical test_sfx_a08_payload
 test_mobile_safe_viewport_rebase test_mobile_safe_menu_content
 test_mobile_safe_embedded_dialogs test_mobile_safe_inspection_layout
 test_official_brand_menus test_a03_confirmed_actions test_m06_mixed_naval'''.split())
TAGS = (set('front rear left right top bottom three_quarter faction_restored lod_6 lod_8 lod_13 move_d0 impact_d1 idle_d0 idle_d1 idle_d2 idle_d3 destroy_d4 destroy_early destroy_late'.split())
        | {'faction_'+str(i) for i in range(8)})
ROLES = '''line scout bulwark piercer artillery assault engineer apc ifv tank spg mlrs mobile_aa sam ew logistics uav_recon fpv loitering ucav attack_heli transport_heli fighter bomber patrol missile_boat corvette frigate destroyer submarine landing_ship usv'''.split()
POSES = ['idle', 'move', 'attack', 'damaged']
ATLAS_PASS = 'PASS raw atlas and configured import match all 128 source frames and manifest regions exactly'
ART_PASS = 'PASS A03 NATIVE ART: 27 variants, 22 structure meshes, 28 real GL frames'


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git_object(kind, raw):
    return hashlib.sha1(kind.encode()+b' '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def tree_from_inventory(raw):
    """Reconstruct Git tree IDs from canonical ASCII git ls-tree -r output."""
    root = {}
    count = 0
    for line in raw.decode('ascii').splitlines():
        m = re.fullmatch(r'(100644|100755|120000) blob ([0-9a-f]{40})\t([!-~][ -~]*)', line)
        need(m is not None, 'Invalid ls-tree entry')
        mode, oid, name = m.groups()
        need('\\' not in name and '"' not in name and not name.startswith('/')
             and all(p not in ('', '.', '..') for p in name.split('/')), 'Unsafe inventory path')
        node = root
        for part in name.split('/')[:-1]:
            node = node.setdefault(part, {})
            need(isinstance(node, dict), 'Inventory file/directory conflict')
        leaf = name.split('/')[-1]
        need(leaf not in node, 'Duplicate inventory path')
        node[leaf] = (mode, oid)
        count += 1
    def pack(node):
        rows = []
        for name, value in node.items():
            is_tree = isinstance(value, dict)
            mode, oid = ('40000', pack(value)) if is_tree else value
            rows.append((name.encode('ascii')+(b'/' if is_tree else b''),
                         mode.encode()+b' '+name.encode('ascii')+b'\0'+bytes.fromhex(oid)))
        return git_object('tree', b''.join(row for _,row in sorted(rows)))
    need(count > 0, 'Empty source inventory')
    return count, pack(root)


def unique_json(raw):
    def pairs(items):
        out = {}
        for key, value in items:
            need(key not in out, 'Duplicate JSON key: '+key)
            out[key] = value
        return out
    return json.loads(raw, object_pairs_hook=pairs)


class Archive:
    def __init__(self, path):
        self.z = zipfile.ZipFile(path)
        try:
            self.names = self.z.namelist()
            need(len(self.names)==len(set(self.names)), 'Duplicate archive entries')
            need(all(not n.startswith('/') and '\\' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/'))
                     for n in self.names), 'Unsafe archive path')
            need(sum(i.file_size for i in self.z.infolist()) <= 256*1024*1024, 'Archive exceeds QA bounds')
            need(self.z.testzip() is None, 'Archive CRC mismatch')
        except BaseException:
            self.z.close()
            raise
    def __enter__(self):
        return self
    def __exit__(self, *_):
        self.z.close()
    def read(self, name):
        matches = [n for n in self.names if PurePosixPath(n).name==name and not n.endswith('/')]
        need(len(matches)==1, 'Missing or ambiguous archive entry: '+name)
        return self.z.read(matches[0])
    def text(self, name):
        return self.read(name).decode('utf-8')


def image_bytes(raw, size):
    try:
        with Image.open(io.BytesIO(raw)) as im:
            need(im.format=='PNG' and im.size==size, 'Wrong PNG size or format')
            im.verify()
        with Image.open(io.BytesIO(raw)) as im:
            im.load()
    except OSError as error:
        raise ValueError('Invalid PNG') from error
    return sha(raw)


def verify_native(path, *, source=SOURCE, tree=TREE, harness=NATIVE, count=2145):
    with Archive(path) as a:
        need((a.text('source_commit.txt').strip(), a.text('source_tree.txt').strip(), a.text('harness_commit.txt').strip())
             == (source, tree, harness), 'Wrong native identity')
        need(tree_from_inventory(a.read('source-tree-inventory.txt'))==(count, tree), 'Native tree inventory mismatch')
        rows = a.text('results.tsv').splitlines()
        need(len(rows)==16 and set(rows)=={'PASS\t'+s for s in SUITES}, 'Incomplete native suite roster')
        need(a.text('test_a03_loitering_art_v1.log').splitlines().count(ART_PASS)==1, 'Missing A03 pass line')
        art = unique_json(a.read('receipt.json'))
        need(art['source_commit']==source and art['revision']=='1.6.0' and art['failures']==0
             and art['variants']==27 and art['artistic_approval'] is False, 'Wrong A03 receipt scope')
        need(art['inventory']=={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}}, 'Wrong A03 geometry budget')
        need(set(art['frames'])==TAGS and len(TAGS)==28, 'Wrong A03 frame roster')
        for tag, row in art['frames'].items():
            need((row['width'],row['height'])==(960,720) and image_bytes(a.read(tag+'.png'),(960,720))==row['png_sha256'], 'Wrong A03 frame digest/dimensions: '+tag)
    return dict(status='PASS_NATIVE_ARCHIVE_CONTENT_ONLY', source_commit=source, source_tree=tree,
                tree_blobs=count, suites=16, a03_frames=28, production_approved=False)


def verify_atlas(path, *, harness=ATLAS):
    with Archive(path) as a:
        need(a.text('source_commit.txt').strip()==harness, 'Wrong atlas identity')
        positive = a.text('positive.log').splitlines()
        restored = a.text('restored.log').splitlines()
        negative = a.text('negative.log')
        need(positive.count(ATLAS_PASS)==restored.count(ATLAS_PASS)==1 and ATLAS_PASS not in negative
             and 'Prebuilt atlas pixels differ from source raster' in negative, 'Atlas positive/negative/restore incomplete')
        config = a.text('corrected.png.import')
        setting = re.findall(r'^process/fix_alpha_border=(true|false)$',config,re.M)
        need(len(setting)==1 and all(any(l.startswith('ATLAS import alpha_border='+setting[0]+' ') for l in lines) for lines in (positive,restored)), 'Atlas alpha border evidence mismatch')
        hashes = {n:sha(a.read(n)) for n in ('corrected.png','stale.png','manifest.json')}
        need(hashes['corrected.png']!=hashes['stale.png'], 'Stale atlas equals corrected bytes')
        for name, log in [('corrected.png','export.log'),('stale.png','stale-export.log')]:
            need(image_bytes(a.read(name),(768,1536))==hashes[name], 'Wrong atlas image digest')
            need(a.text(log).splitlines().count('PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+hashes[name])==1, 'Atlas export digest mismatch: '+name)
        recorded = {}
        for line in a.text('asset.sha256').splitlines():
            m = re.fullmatch(r'([0-9a-f]{64})  (.+)', line)
            need(m is not None, 'Invalid atlas hash manifest')
            n = PurePosixPath(m[2]).name
            need(n not in recorded, 'Duplicate atlas hash row')
            recorded[n]=m[1]
        need(recorded==hashes, 'Atlas hash manifest mismatch')
        manifest = unique_json(a.read('manifest.json'))
        need(manifest['schema']==1 and manifest['size']==[768,1536] and manifest['cell_px']==96 and manifest['columns']==8
             and manifest['poses']==POSES and manifest['atlas']=='tarvoka_units_32x4.png', 'Wrong atlas manifest metadata')
        expected = {role+'/'+pose:[i%8*96,(i//8*4+j)*96,96,96] for i,role in enumerate(ROLES) for j,pose in enumerate(POSES)}
        need(len(expected)==128 and manifest['frames']==expected, 'Wrong atlas manifest frame regions')
    return dict(status='PASS_ATLAS_ARCHIVE_CONTENT_ONLY', atlas_harness=harness, frames=128,
                corrected_sha256=hashes['corrected.png'], stale_sha256=hashes['stale.png'], production_approved=False)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('kind',choices=['native','atlas']);p.add_argument('archive',type=Path)
    a=p.parse_args()
    print(json.dumps((verify_native if a.kind=='native' else verify_atlas)(a.archive),indent=2,sort_keys=True))
