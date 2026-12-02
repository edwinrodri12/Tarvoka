import io
import json
import struct
import subprocess
import tarfile
import tempfile
import unittest
import zipfile
import zlib
from functools import lru_cache
from pathlib import Path

import review_medic_evidence as audit

SOURCE = 'a' * 40
ART = 'b' * 40


def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


@lru_cache(maxsize=10)
def image(width, height, blank=False, head=False):
    bg, fg = bytes((20, 35, 45)), bytes((200, 200, 200))
    n = width // (5 if head else 10)
    end = height if head else height*9//10
    rows = [b'\0' + (bg * width if blank or not height//10 <= y < end else bg*(width//2-n) + fg*(2*n) + bg*(width-width//2-n)) for y in range(height)]
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(b''.join(rows))) + chunk(b'IEND', b'')


class MedicEvidenceTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.count = 0
        self.manifest = {'medic_preview_revision': 'V78', 'source_commit': SOURCE, 'medic_art_source_commit': ART,
                         'medic_preview_sculpt_sha256': '1'*64, 'medic_preview_kit_sha256': '2'*64, 'bundle_sha256': '3'*64}

    def make(self, mutate=None, public=False):
        files = {} if public else {'studio-version.json': json.dumps(self.manifest)}
        for view, (w,h) in audit.VIEWS.items():
            medic = dict(audit.PARTS, **{k: 4 for k in audit.EXTRA}, revision='V78', role='infantry_medic', lod=13,
                         review_only=True, native_viewport=True, protected_collar=True, panoramic_lens=True, fitted_optics=True,
                         visible_meshes=144, transparent_meshes=[], framing={'focus':'general','zoom':1,'width_ratio':.32,'height_ratio':.78,
                         'center_x_ratio':0,'center_y_ratio':0,'viewport_width':w,'viewport_height':h})
            receipt = {'name':view,'source_commit':SOURCE,'errors':[],'medicalLink':1,'medic':medic,
                       'pixel_proof':{'rect':[0,0,w,h],'margins':[.4,.1,.4,.1],'background_ratio':.84,'foreground_ratio':.16,'height_ratio':.8}}
            files[f'medic-{view}.json'] = json.dumps(receipt)
            files[f'medic-{view}.png'] = image(w,h)
        if mutate:
            mutate(files)
        self.count += 1
        p = self.root / f'{self.count}.zip'
        with zipfile.ZipFile(p, 'w') as z:
            for name, data in files.items():
                z.writestr(name, data)
        return p

    def check(self, path, **kwargs):
        return audit.evidence(path, 'V78', SOURCE, ART, **kwargs)

    @staticmethod
    def change(files, key, value, group=None):
        name = 'medic-desktop.json'
        data = json.loads(files[name])
        (data[group] if group else data)[key] = value
        files[name] = json.dumps(data)

    @staticmethod
    @lru_cache(maxsize=2)
    def head_pixels(w, h):
        import math
        roi = [math.ceil(w*(.5-.32*.5)), math.ceil(h*(.5-.78*.5)),
               math.floor(w*(.5+.32*.5)), math.floor(h*.5)]
        head_image = image(w,h,head=True)
        bg, fg = audit.pixel_fractions(head_image,(0,0,w,h))
        n = w//5
        return dict(head_roi=roi,head_foreground_ratio=audit.pixel_fractions(head_image,roi)[1],
                    background_ratio=bg,foreground_ratio=fg,margins=[(w//2-n)/w,(h//10)/h,(w-w//2-n)/w,0],
                    height_ratio=(h-h//10)/h)

    def add_head_views(self, files):
        for view, (w,h) in audit.VIEWS.items():
            name = f'medic-{view}.json'
            row = json.loads(files[name])
            row['headLink'] = 1
            row['medic']['framing']['camera_size'] = 3.6
            files[name] = json.dumps(row)
            row['name'] = view+'-head'
            row['medic']['framing'].update(focus='helmet',camera_size=1.4,front_alignment=.9998)
            row['pixel_proof'].update(self.head_pixels(w,h))
            files[f'medic-{view}-head.json'] = json.dumps(row)
            files[f'medic-{view}-head.png'] = image(w,h,head=True)

    def test_all_png_filters_and_rgba(self):
        # Reference encoder independent of the auditor. Every row uses a
        # different PNG predictor; both RGB and RGBA must decode identically.
        w, h = 20, 10
        for bpp in (3, 4):
            prev = bytes(w*bpp)
            rows = []
            for y in range(h):
                kind = y % 5
                row = b''.join(bytes((20,35,45) if x < w//2 else (180,190,200)) + (b'\xff' if bpp==4 else b'') for x in range(w))
                encoded = bytearray()
                for i, value in enumerate(row):
                    a, b, c = row[i-bpp] if i >= bpp else 0, prev[i], prev[i-bpp] if i >= bpp else 0
                    p = a+b-c
                    pa,pb,pc = abs(p-a),abs(p-b),abs(p-c)
                    paeth = min(((pa,0,a),(pb,1,b),(pc,2,c)))[2]
                    pred = (0,a,b,(a+b)//2,paeth)[kind]
                    encoded.append((value-pred)&255)
                rows.append(bytes([kind])+encoded)
                prev = row
            data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w,h,8,6 if bpp==4 else 2,0,0,0)) + chunk(b'IDAT',zlib.compress(b''.join(rows))) + chunk(b'IEND',b'')
            import hashlib
            decoded=hashlib.sha256()
            self.assertEqual(audit.pixel_fractions(data,(0,0,w,h),decoded),(.5,.5))
            reference=(bytes((20,35,45))*(w//2)+bytes((180,190,200))*(w-w//2))*h
            self.assertEqual(decoded.hexdigest(),hashlib.sha256(reference).hexdigest())

    def test_pre_and_public(self):
        pre = self.check(self.make())
        post = self.check(self.make(public=True), manifest=pre['manifest'])
        self.assertEqual(pre['views'], post['views'])
        self.assertFalse(post['bundle_checked'])
        self.assertAlmostEqual(pre['views']['desktop']['decoded_foreground'], .16, places=2)

    def test_stale_commit(self):
        with self.assertRaisesRegex(ValueError, 'stale receipt'):
            self.check(self.make(lambda f: self.change(f, 'source_commit', 'c'*40)))

    def test_v83_v84_v85_v86_v87_require_cumulative_geometry(self):
        def receipt_for(files, revision, field=None, count=None, target=None):
            for view in audit.VIEWS:
                name = f'medic-{view}.json'
                receipt = json.loads(files[name])
                medic = receipt['medic']
                medic.update(revision=revision, tucked_sleeves=2, continuous_seams=2,
                             dorsal_badge=1, pack_closure=1)
                if revision in ('V84', 'V85', 'V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                    medic['waist_bevel'] = 2
                if revision in ('V85', 'V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                    medic['strap_identifiers'] = 2
                if revision in ('V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                    medic['front_plates'] = 3
                if revision in ('V87', 'V88', 'V91', 'V92', 'V93'):
                    medic['service_stance'] = True
                    medic['service_lowered'] = False
                if revision in ('V88', 'V91', 'V92', 'V93'):
                    medic['service_attention'] = True
                    medic['service_focused'] = False
                if revision in ('V91', 'V92', 'V93'):
                    medic.update(face_parts=8, face_triangles=720, face_optics=4)
                if revision in ('V92', 'V93'):
                    medic.update(ear_rings=2,jaw_integrated=True,smooth_helmet=True)
                if revision == 'V93':
                    medic['legacy_clearance']=3
                if field and view == target:
                    if count is None:
                        medic.pop(field, None)
                    else:
                        medic[field] = count
                files[name] = json.dumps(receipt)
            if revision in ('V92', 'V93'):
                self.add_head_views(files)

        for revision in ('V83', 'V84', 'V85', 'V86', 'V87'):
            self.manifest['medic_preview_revision'] = revision
            def valid(files):
                receipt_for(files, revision)
            pre = audit.evidence(self.make(valid), revision, SOURCE, ART)
            post = audit.evidence(self.make(valid, public=True), revision, SOURCE, ART,
                                  manifest=pre['manifest'])
            self.assertEqual(pre['views'], post['views'])
            fields = [('pack_closure', 1)]
            if revision in ('V84', 'V85', 'V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                fields.append(('waist_bevel', 2))
            if revision in ('V85', 'V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                fields.append(('strap_identifiers', 2))
            if revision in ('V86', 'V87', 'V88', 'V91', 'V92', 'V93'):
                fields.append(('front_plates', 3))
                fields.extend([('dorsal_badge', 1), ('continuous_seams', 2), ('tucked_sleeves', 2)])
            for field, expected in fields:
                for view in audit.VIEWS:
                    for count in (None, 0, expected+1, True, str(expected), float(expected)):
                        with self.subTest(revision=revision, field=field, view=view, count=count), self.assertRaisesRegex(ValueError, field):
                            audit.evidence(self.make(lambda files: receipt_for(files, revision, field, count, view)), revision, SOURCE, ART)

            if revision == 'V87':
                for field, values in (('service_stance', (None, False, 1, 0, 'true')),
                                      ('service_lowered', (None, True, 0, 1, 'false'))):
                    for view in audit.VIEWS:
                        for value in values:
                            with self.subTest(field=field, view=view, value=value), self.assertRaisesRegex(ValueError, field):
                                audit.evidence(self.make(lambda files: receipt_for(files, revision, field, value, view)), revision, SOURCE, ART)

        # V88 inherits all V87 validation; focus on new strict booleans and
        # one inherited geometry field without repeating all older PNG decodes.
        revision = 'V88'
        self.manifest['medic_preview_revision'] = revision
        pre = audit.evidence(self.make(lambda f: receipt_for(f, revision)), revision, SOURCE, ART)
        post = audit.evidence(self.make(lambda f: receipt_for(f, revision), public=True), revision, SOURCE, ART, manifest=pre['manifest'])
        self.assertEqual(pre['views'], post['views'])
        for field, values in (('service_attention', (None, False, 1, 'true')),
                              ('service_focused', (None, True, 0, 'false')),
                              ('front_plates', (None, 2))):
            for view in audit.VIEWS:
                for value in values:
                    with self.subTest(revision=revision, field=field, view=view, value=value), self.assertRaisesRegex(ValueError, field):
                        audit.evidence(self.make(lambda f: receipt_for(f, revision, field, value, view)), revision, SOURCE, ART)

        revision = 'V91'
        self.manifest['medic_preview_revision'] = revision
        audit.evidence(self.make(lambda f: receipt_for(f, revision)), revision, SOURCE, ART)
        for field, expected in (('face_parts',8),('face_triangles',720),('face_optics',4)):
            for value in (None, 0, expected+1, float(expected), str(expected), True):
                with self.subTest(field=field,value=value), self.assertRaisesRegex(ValueError,field):
                    audit.evidence(self.make(lambda f: receipt_for(f,revision,field,value,'desktop')),revision,SOURCE,ART)

        revision = 'V92'
        self.manifest.update(medic_preview_revision=revision,medic_head_link=1)
        audit.evidence(self.make(lambda f: receipt_for(f, revision)), revision, SOURCE, ART)
        for field, values in (('ear_rings',(None,0,1,3,True,'2',2.0)),('jaw_integrated',(None,False,1,'true')),('smooth_helmet',(None,False,1,'true'))):
            for value in values:
                with self.subTest(field=field,value=value), self.assertRaisesRegex(ValueError,field):
                    audit.evidence(self.make(lambda f: receipt_for(f,revision,field,value,'desktop')),revision,SOURCE,ART)

        revision = 'V93'
        self.manifest['medic_preview_revision'] = revision
        audit.evidence(self.make(lambda f: receipt_for(f,revision)),revision,SOURCE,ART)
        for value in (None,0,1,2,4,True,'3',3.0):
            with self.subTest(value=value),self.assertRaisesRegex(ValueError,'legacy_clearance'):
                audit.evidence(self.make(lambda f: receipt_for(f,revision,'legacy_clearance',value,'desktop')),revision,SOURCE,ART)

    def test_head_link_contract(self):
        self.manifest.update(medic_preview_revision='V92',medic_head_link=1)
        def proof(files):
            for view in audit.VIEWS:
                name=f'medic-{view}.json'
                row=json.loads(files[name])
                row['headLink']=1
                row['medic'].update(revision='V92',tucked_sleeves=2,continuous_seams=2,dorsal_badge=1,pack_closure=1,
                    waist_bevel=2,strap_identifiers=2,front_plates=3,service_stance=True,service_lowered=False,
                    service_attention=True,service_focused=False,face_parts=8,face_triangles=720,face_optics=4,
                    ear_rings=2,jaw_integrated=True,smooth_helmet=True)
                files[name]=json.dumps(row)
            self.add_head_views(files)
        pre=audit.evidence(self.make(proof),'V92',SOURCE,ART)
        self.assertEqual(set(pre['views']),set(audit.VIEWS)|set(audit.HEAD_VIEWS))
        post=audit.evidence(self.make(proof,public=True),'V92',SOURCE,ART,manifest=pre['manifest'])
        self.assertEqual(pre['views'],post['views'])
        for field,value,match in (('focus','general','wrong focus'),('camera_size',3.6,'did not magnify'),('front_alignment',.72,'not face-on'),('front_alignment',None,'not face-on')):
            def invalid(files):
                proof(files)
                name='medic-desktop-head.json'
                row=json.loads(files[name])
                row['medic']['framing'][field]=value
                files[name]=json.dumps(row)
            with self.subTest(field=field),self.assertRaisesRegex(ValueError,match):
                audit.evidence(self.make(invalid),'V92',SOURCE,ART)
        def invalid_roi(files):
            proof(files)
            name='medic-desktop-head.json'
            row=json.loads(files[name])
            row['pixel_proof']['head_roi'][0]+=20
            files[name]=json.dumps(row)
        with self.assertRaisesRegex(ValueError,'wrong head pixel rectangle'):
            audit.evidence(self.make(invalid_roi),'V92',SOURCE,ART)
        def invalid_fg(files):
            proof(files)
            name='medic-desktop-head.json'
            row=json.loads(files[name])
            row['pixel_proof']['head_foreground_ratio']=.12
            files[name]=json.dumps(row)
        with self.assertRaisesRegex(ValueError,'head pixels contradict'):
            audit.evidence(self.make(invalid_fg),'V92',SOURCE,ART)
        def reused_pixels(files):
            proof(files)
            data=files['medic-desktop.png']
            pos=8
            compressed=[]
            header=None
            while pos<len(data):
                n=struct.unpack_from('>I',data,pos)[0]
                kind=data[pos+4:pos+8]
                if kind==b'IHDR':
                    header=data[pos+8:pos+8+n]
                elif kind==b'IDAT':
                    compressed.append(data[pos+8:pos+8+n])
                pos+=n+12
            changed=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)+chunk(b'IDAT',zlib.compress(zlib.decompress(b''.join(compressed)),0))+chunk(b'IEND',b'')
            self.assertNotEqual(changed,data)
            files['medic-desktop-head.png']=changed
        with self.assertRaisesRegex(ValueError,'reused body pixels'):
            audit.evidence(self.make(reused_pixels),'V92',SOURCE,ART)
        def missing(files):
            proof(files)
            del files['medic-desktop-head.png']
        with self.assertRaisesRegex(ValueError,'missing or unversioned'):
            audit.evidence(self.make(missing),'V92',SOURCE,ART)

    def test_modern_head_link_flag_cannot_be_omitted_or_falsified(self):
        # Missing flag used to silently opt a modern artifact out of both
        # helmet screenshots, allowing a body-only evidence archive.
        for revision in ('V92', 'V93'):
            self.manifest['medic_preview_revision'] = revision
            for value in (None, False, True, 0, 2, '1', 1.0):
                if value is None:
                    self.manifest.pop('medic_head_link', None)
                else:
                    self.manifest['medic_head_link'] = value
                with self.subTest(revision=revision,value=value), self.assertRaisesRegex(ValueError, 'mandatory medical head-link'):
                    audit.evidence(self.make(),revision,SOURCE,ART)
                with self.subTest(revision=revision,value=value,public=True), self.assertRaisesRegex(ValueError, 'mandatory medical head-link'):
                    audit.evidence(self.make(public=True),revision,SOURCE,ART,manifest=self.manifest)
            self.manifest['medic_head_link'] = 1
            with self.assertRaisesRegex(ValueError,'missing or unversioned'):
                audit.evidence(self.make(),revision,SOURCE,ART)
            with self.assertRaisesRegex(ValueError,'missing or unversioned'):
                audit.evidence(self.make(public=True),revision,SOURCE,ART,manifest=self.manifest)

    def test_v82_requires_one_dorsal_badge(self):
        self.manifest['medic_preview_revision'] = 'V82'
        def v82(files, count=1, target=None):
            for view in audit.VIEWS:
                name = f'medic-{view}.json'
                receipt = json.loads(files[name])
                receipt['medic']['revision'] = 'V82'
                receipt['medic']['tucked_sleeves'] = 2
                receipt['medic']['continuous_seams'] = 2
                if target is None or view != target:
                    receipt['medic']['dorsal_badge'] = 1
                elif count is not None:
                    receipt['medic']['dorsal_badge'] = count
                files[name] = json.dumps(receipt)
        pre = audit.evidence(self.make(v82), 'V82', SOURCE, ART)
        self.assertEqual(pre['manifest']['medic_preview_revision'], 'V82')
        post = audit.evidence(self.make(v82, public=True), 'V82', SOURCE, ART, manifest=pre['manifest'])
        self.assertEqual(pre['views'], post['views'])
        for view in audit.VIEWS:
            for count in (None, 0, 2, True, '1', 1.0):
                with self.subTest(view=view, count=count), self.assertRaisesRegex(ValueError, 'dorsal_badge'):
                    audit.evidence(self.make(lambda files: v82(files, count, view)), 'V82', SOURCE, ART)

    def test_v81_requires_two_continuous_seams(self):
        self.manifest['medic_preview_revision'] = 'V81'
        def v81(files, count=2, target=None):
            for view in audit.VIEWS:
                name = f'medic-{view}.json'
                receipt = json.loads(files[name])
                receipt['medic']['revision'] = 'V81'
                receipt['medic']['tucked_sleeves'] = 2
                if target is None or view != target:
                    receipt['medic']['continuous_seams'] = 2
                elif count is not None:
                    receipt['medic']['continuous_seams'] = count
                files[name] = json.dumps(receipt)
        pre = audit.evidence(self.make(v81), 'V81', SOURCE, ART)
        self.assertEqual(pre['manifest']['medic_preview_revision'], 'V81')
        post = audit.evidence(self.make(v81, public=True), 'V81', SOURCE, ART, manifest=pre['manifest'])
        self.assertEqual(pre['views'], post['views'])
        for view in audit.VIEWS:
            for count in (None, 0, 1, 3, True, '2', 2.0):
                with self.subTest(view=view, count=count), self.assertRaisesRegex(ValueError, 'continuous_seams'):
                    audit.evidence(self.make(lambda files: v81(files, count, view)), 'V81', SOURCE, ART)

    def test_v80_requires_two_tucked_sleeves(self):
        self.manifest['medic_preview_revision'] = 'V80'
        def v80(files, count=2):
            for view in audit.VIEWS:
                name = f'medic-{view}.json'
                receipt = json.loads(files[name])
                receipt['medic']['revision'] = 'V80'
                if count is not None:
                    receipt['medic']['tucked_sleeves'] = count
                files[name] = json.dumps(receipt)
        self.assertEqual(audit.evidence(self.make(v80), 'V80', SOURCE, ART)['manifest']['medic_preview_revision'], 'V80')
        for count in (None, 1, 4, True, '2'):
            with self.subTest(count=count), self.assertRaisesRegex(ValueError, 'tucked_sleeves'):
                audit.evidence(self.make(lambda files: v80(files, count)), 'V80', SOURCE, ART)

    def test_v79_requires_sleeve_clearance(self):
        self.manifest['medic_preview_revision'] = 'V79'
        def v79(files):
            for view in audit.VIEWS:
                name = f'medic-{view}.json'
                receipt = json.loads(files[name])
                receipt['medic']['revision'] = 'V79'
                files[name] = json.dumps(receipt)
        p = self.make(v79)
        self.assertEqual(audit.evidence(p, 'V79', SOURCE, ART)['manifest']['medic_preview_revision'], 'V79')
        def wrong(files):
            v79(files)
            self.change(files, 'sleeve_clearance', 3, 'medic')
        with self.assertRaisesRegex(ValueError, 'sleeve_clearance'):
            audit.evidence(self.make(wrong), 'V79', SOURCE, ART)
        def missing(files):
            v79(files)
            name = 'medic-desktop.json'
            receipt = json.loads(files[name])
            receipt['medic'].pop('sleeve_clearance')
            files[name] = json.dumps(receipt)
        with self.assertRaisesRegex(ValueError, 'sleeve_clearance'):
            audit.evidence(self.make(missing), 'V79', SOURCE, ART)

    def test_wrong_rim(self):
        with self.assertRaisesRegex(ValueError, 'shoulder_rims'):
            self.check(self.make(lambda f: self.change(f, 'shoulder_rims', 3, 'medic')))

    def test_transparency(self):
        with self.assertRaisesRegex(ValueError, 'visible meshes'):
            self.check(self.make(lambda f: self.change(f, 'transparent_meshes', ['helmet'], 'medic')))

    def test_clipping(self):
        with self.assertRaisesRegex(ValueError, 'clipped'):
            self.check(self.make(lambda f: self.change(f, 'margins', [.4,0,.4,.2], 'pixel_proof')))

    def test_blank_png(self):
        with self.assertRaisesRegex(ValueError, 'PNG pixels contradict'):
            self.check(self.make(lambda f: f.update({'medic-desktop.png': image(1280,720,True)})))

    def test_wrong_png_size(self):
        with self.assertRaisesRegex(ValueError, 'PNG dimensions'):
            self.check(self.make(lambda f: f.update({'medic-desktop.png': image(844,390)})))

    def test_corrupt_png(self):
        with self.assertRaisesRegex(ValueError, 'PNG CRC'):
            self.check(self.make(lambda f: f.update({'medic-desktop.png': image(1280,720)[:-1]+b'\0'})))

    def test_extra_archive_entry(self):
        with self.assertRaisesRegex(ValueError, 'archive entries'):
            self.check(self.make(lambda f: f.update({'../outside': b'bad'})))

    def test_duplicate_json(self):
        with self.assertRaisesRegex(ValueError, 'duplicate JSON'):
            self.check(self.make(lambda f: f.update({'studio-version.json': '{"source_commit":"x","source_commit":"y"}'})))

    def test_wrong_manifest_and_bundle(self):
        p = self.make()
        with self.assertRaisesRegex(ValueError, 'manifest mismatch'):
            audit.evidence(p, 'V77', SOURCE, ART)
        bundle = self.root / 'index.pck'
        bundle.write_bytes(b'bad')
        with self.assertRaisesRegex(ValueError, 'bundle SHA'):
            self.check(p, bundle=bundle)
        self.manifest['bundle_sha256'] = audit.file_digest(bundle)
        self.assertTrue(self.check(self.make(), bundle=bundle)['bundle_checked'])

    def pages(self, members):
        buf = io.BytesIO()
        with tarfile.open(fileobj=buf, mode='w') as tar:
            for name, data in members:
                member = tarfile.TarInfo(name)
                member.size = len(data)
                tar.addfile(member, io.BytesIO(data))
        self.count += 1
        p = self.root / f'pages-{self.count}.zip'
        with zipfile.ZipFile(p, 'w') as z:
            z.writestr('artifact.tar', buf.getvalue())
        return p

    def test_root_pages_package_not_apc(self):
        root = b'actual medical root PCK'
        self.manifest['bundle_sha256'] = audit.digest(root)
        manifest = json.dumps(self.manifest).encode()
        p = self.pages([('./apc/index.pck', b'wrong APC'), ('./index.pck', root), ('./studio-version.json', manifest)])
        self.assertEqual(audit.pages_archive(p, self.manifest), {'sha256':audit.digest(root),'bytes':len(root)})
        p = self.pages([('./apc/index.pck', root), ('./studio-version.json', manifest)])
        with self.assertRaisesRegex(ValueError, 'missing root'):
            audit.pages_archive(p, self.manifest)
        p = self.pages([('./index.pck', b'wrong root'), ('./apc/index.pck', root), ('./studio-version.json', manifest)])
        with self.assertRaisesRegex(ValueError, 'root Pages bundle SHA'):
            audit.pages_archive(p, self.manifest)

    def test_duplicate_root_and_stale_manifest(self):
        root = b'PCK'
        self.manifest['bundle_sha256'] = audit.digest(root)
        manifest = json.dumps(self.manifest).encode()
        p = self.pages([('index.pck', root), ('./index.pck', root), ('studio-version.json', manifest)])
        with self.assertRaisesRegex(ValueError, 'duplicate root'):
            audit.pages_archive(p, self.manifest)
        stale = dict(self.manifest, source_commit='c'*40)
        p = self.pages([('index.pck', root), ('studio-version.json', json.dumps(stale).encode())])
        with self.assertRaisesRegex(ValueError, 'Pages manifest differs'):
            audit.pages_archive(p, self.manifest)

    def test_git_snapshot_exact_refs(self):
        repo = self.root / 'repo'
        repo.mkdir()
        def git(*args):
            return subprocess.check_output(['git','-C',str(repo),*args], stderr=subprocess.STDOUT).decode().strip()
        git('init','-q'); git('config','user.name','QA'); git('config','user.email','qa@example.invalid')
        ui = repo/'scripts/ui'; ui.mkdir(parents=True)
        (ui/audit.PAIRS[0][0]).write_bytes(b'class_name TarvokaInfantrySculptFinishV2\n')
        (ui/audit.PAIRS[1][0]).write_bytes(b'class_name TarvokaInfantryVariantsV4\npreload("res://scripts/ui/InfantrySculptFinishV2.gd")\n')
        git('add','.'); git('commit','-qm','art'); art=git('rev-parse','HEAD')
        (ui/audit.PAIRS[0][1]).write_bytes(b'class_name TarvokaMedicStudioSculptReview\n')
        kit=ui/audit.PAIRS[1][1]
        kit.write_bytes(b'class_name TarvokaMedicStudioKitReview\npreload("res://scripts/ui/MedicStudioSculptReview.gd")\n')
        git('add','.'); git('commit','-qm','studio'); studio=git('rev-parse','HEAD')
        expected=audit.snapshot(ui,ui)
        kit.write_bytes(kit.read_bytes()+b'# uncommitted drift\n')
        self.assertEqual(audit.git_snapshot(repo,art,studio),expected)
        git('add','.'); git('commit','-qm','drift')
        with self.assertRaisesRegex(ValueError, 'snapshot drift'):
            audit.git_snapshot(repo,art,git('rev-parse','HEAD'))
        with self.assertRaisesRegex(ValueError, 'full commit'):
            audit.git_snapshot(repo,art,'HEAD')

    def test_snapshot_exact_and_drift(self):
        art, studio = self.root/'art', self.root/'studio'
        art.mkdir(); studio.mkdir()
        (art/audit.PAIRS[0][0]).write_bytes(b'class_name TarvokaInfantrySculptFinishV2\n')
        (studio/audit.PAIRS[0][1]).write_bytes(b'class_name TarvokaMedicStudioSculptReview\n')
        (art/audit.PAIRS[1][0]).write_bytes(b'class_name TarvokaInfantryVariantsV4\npreload("res://scripts/ui/InfantrySculptFinishV2.gd")\n')
        kit = studio/audit.PAIRS[1][1]
        kit.write_bytes(b'class_name TarvokaMedicStudioKitReview\npreload("res://scripts/ui/MedicStudioSculptReview.gd")\n')
        hashes = audit.snapshot(art, studio)
        self.manifest.update(hashes)
        self.assertTrue(self.check(self.make(), hashes=hashes)['snapshot_checked'])
        kit.write_bytes(kit.read_bytes()+b'# drift\n')
        with self.assertRaisesRegex(ValueError, 'snapshot drift'):
            audit.snapshot(art, studio)


if __name__ == '__main__':
    unittest.main()
