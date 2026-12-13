"""Synthetic contract tests only; no Godot render or actual PCK certification."""
import copy
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from PIL import Image, ImageDraw

AUDITOR = Path(__file__).with_name('review_guard_body_preset_webgl.py').resolve()
COMMIT = 'a' * 40
MASKS = [0, 4095, 0, 2048, 4095, 2048, 0]
NAMES = ['original', 'full', 'restored', 'arm', 'mixed_full', 'mixed_restored', 'final']
PBR = 2 | 4 | 8 | 16 | 32 | 64 | 128 | 512 | 2048
SOURCE = {
    'guard_preset_sha256': 'scripts/ui/InfantryGuardBodyPreset.gd',
    'guard_arm_sha256': 'scripts/ui/InfantryGuardArmTextileReview.gd',
    'guard_studio_sha256': 'scripts/ui/BastionStudioAdapter.gd',
    'guard_pointer_replay_sha256': 'tools/check_guard_lower_face_webgl.cjs',
    'guard_preset_replay_sha256': 'tools/check_guard_body_preset_webgl.cjs',
    'guard_preset_audit_sha256': 'tools/review_guard_body_preset_webgl.py',
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def parts(mask):
    owners = {'FaccionCinturon': 1, 'V2_CorazaPectoralHermetica': 16,
              'V2_MochilaOrganica': 32, 'ReceptorFusil': 8, 'CulataFusil': 8,
              'OpticaFusil': 8, 'V2_GuardamanosFusil': 8}
    for side in (-1, 1):
        for name, bit in [('Hombrera', 2), ('V2_Suela', 4), ('Rodillera', 65),
                          ('BolsilloPierna', 65), ('V2_MusloTaper', 128),
                          ('V2_PantorrillaTaper', 128), ('V3_IdentidadRodillaMapa', 256),
                          ('V2_BotaMoldeada', 512), ('V2_PunteraProtegida', 1024),
                          ('V2_MangaCerrada', 2048), ('V2_AntebrazoCerrado', 2048)]:
            owners[f'{name}_{side}'] = bit
    result = []
    atlas = 0
    for i, (name, bit) in enumerate(sorted(owners.items())):
        row = dict(name=name, owner_mask=bit, id=str(100+i), mesh=str(200+i),
                   material=str(300+i), maps=['', '', ''], normal_enabled=False,
                   opaque=True, triangles=12, position=[0, 0, 0], size=[1, 1, 1], color=[1, 1, 1, 1])
        if mask & bit:
            row['mesh'] = str(400+i)
            if mask & bit & PBR:
                group = 11 + int('Manga' in name) if bit == 2048 else atlas % 11
                if bit != 2048:
                    atlas += 1
                row.update(material=str(500+i), normal_enabled=True,
                           maps=[str(1000+group*3+j) for j in range(3)])
        result.append(row)
    return result


class PresetAuditTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.out = self.root / 'build/qa/guard-body-preset-webgl'
        self.out.mkdir(parents=True)
        bundle = self.out / 'index.pck'
        bundle.write_bytes(b'synthetic bundle, not Godot')
        self.manifest = dict(source_commit=COMMIT, bundle_sha256=sha(bundle))
        for key, name in SOURCE.items():
            file = self.root / name
            file.parent.mkdir(parents=True, exist_ok=True)
            if key == 'guard_preset_audit_sha256':
                shutil.copyfile(AUDITOR, file)
            else:
                file.write_text('synthetic source ' + name, encoding='utf-8')
            self.manifest[key] = sha(file)
        self.report = dict(source_commit=COMMIT, bundle_sha256=sha(bundle), rows=[])
        for w, h, mobile in [(1280, 720, False), (844, 390, True)]:
            owner = str(w)
            original = Image.new('RGBA', (w, h), (10, 20, 30, 255))
            for j in range(32):
                original.putpixel((20+j, 20), (j, 0, 0, 255))
            full = original.copy()
            ImageDraw.Draw(full).rectangle((100, 100, 109, 109), fill=(255, 0, 0, 255))
            arm = original.copy()
            ImageDraw.Draw(arm).rectangle((100, 100, 104, 104), fill=(0, 255, 0, 255))
            row = dict(width=w, height=h, mobile=mobile, owner=owner, holder=[0,0,1,1],
                       errors=[], frames=[], input=[dict(kind='touchstart' if mobile else 'pointerdown', trusted=True, target='CANVAS') for _ in range(6)])
            if mobile:
                row['input'].append(dict(kind='touchmove', trusted=True, target='CANVAS'))
            serials = {'arm': 0, 'preset': 0}
            for i, (name, mask) in enumerate(zip(NAMES, MASKS)):
                image = full if mask == 4095 else arm if mask == 2048 else original
                file = self.out / f'{w}x{h}_{name}.png'
                image.save(file)
                receipt = None
                if i:
                    key = 'arm' if i in (3, 6) else 'preset'
                    serials[key] += 1
                    active = mask == (2048 if key == 'arm' else 4095)
                    receipt = dict(actor=owner, serial=serials[key], accepted=True, requested=active,
                                   active=active, same_actor=True, same_camera=True, same_viewport=True)
                    if key == 'preset':
                        receipt.update(before_mask=MASKS[i-1], after_mask=mask)
                row['frames'].append(dict(name=name, file=file.name, sha256=sha(file), mask=mask,
                    preset_active=mask==4095, triangles=5720 if mask==4095 else 5508,
                    changed=100 if mask==4095 else 25 if mask==2048 else 0, receipt=receipt,
                    resources=dict(actor=owner, mask=mask, parts=parts(mask),
                                   unique_textures=39 if mask==4095 else 6 if mask==2048 else 0)))
            self.report['rows'].append(row)

    def run_audit(self, expected=True):
        (self.out/'studio-version.json').write_text(json.dumps(self.manifest))
        (self.out/'report.json').write_text(json.dumps(self.report))
        env = dict(os.environ, GITHUB_SHA=COMMIT)
        env.pop('PYTHONOPTIMIZE', None)
        result = subprocess.run([sys.executable, 'tools/review_guard_body_preset_webgl.py'], cwd=self.root,
                                env=env, capture_output=True, text=True, timeout=20)
        if expected:
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn('PASS independent Guard preset raster and pointer audit', result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout)
            self.assertNotIn('PASS independent Guard preset', result.stdout)

    def frame(self, index):
        return self.report['rows'][0]['frames'][index]

    def test_valid(self): self.run_audit()
    def rewrite_resource_ids(self, transform):
        for row in self.report['rows']:
            for frame in row['frames']:
                for part in frame['resources']['parts']:
                    for key in ('mesh', 'material'):
                        part[key] = transform(part[key])
                    part['maps'] = [transform(x) if x else x for x in part['maps']]

    def test_signed_resource_ids(self):
        # Actual Godot WebGL RefCounted IDs can use the signed high bit.
        self.rewrite_resource_ids(lambda x: str(-(2**63)+int(x)))
        self.run_audit()

    def test_invalid_resource_ids(self):
        original = copy.deepcopy(self.report)
        for bad in ('0', '-0', '0300', '-0300', '+300', '3e2',
                    '9223372036854775808', '-9223372036854775809'):
            with self.subTest(bad=bad):
                self.report = copy.deepcopy(original)
                self.rewrite_resource_ids(lambda x: bad if x == '300' else x)
                self.run_audit(False)

    def test_source_drift(self):
        (self.root/SOURCE['guard_arm_sha256']).write_text('modified'); self.run_audit(False)
    def test_bundle_drift(self):
        (self.out/'index.pck').write_bytes(b'wrong'); self.run_audit(False)
    def test_png_drift(self):
        (self.out/self.frame(1)['file']).write_bytes(b'wrong'); self.run_audit(False)
    def test_duplicate_part(self):
        self.frame(0)['resources']['parts'][1]['id']=self.frame(0)['resources']['parts'][0]['id']; self.run_audit(False)
    def test_wrong_layer(self):
        self.frame(0)['resources']['parts'][0]['owner_mask']=2; self.run_audit(False)
    def test_repeated_callback(self):
        self.frame(2)['receipt']['serial']=1; self.run_audit(False)
    def test_wrong_previous_mask(self):
        self.frame(4)['receipt']['before_mask']=0; self.run_audit(False)
    def test_stale_actor(self):
        self.frame(1)['receipt']['actor']='9'; self.run_audit(False)
    def test_texture_drift(self):
        p=next(p for p in self.frame(4)['resources']['parts'] if p['owner_mask']==2048)
        p['maps'][0]='9999'; self.run_audit(False)
    def test_warm_identity_drift(self):
        self.frame(4)['resources']['parts'][0]['mesh']='9999'; self.run_audit(False)
    def test_full_arm_raster_alias(self):
        for row in self.report['rows']:
            arm = row['frames'][3]
            for index in (1, 4):
                target = row['frames'][index]
                file = self.out / target['file']
                shutil.copyfile(self.out / arm['file'], file)
                target.update(sha256=sha(file), changed=arm['changed'])
        self.run_audit(False)

    def test_mobile_full_arm_single_pixel_difference(self):
        row = self.report['rows'][1]
        arm = row['frames'][3]
        with Image.open(self.out / arm['file']) as source:
            image = source.convert('RGBA')
        image.putpixel((200, 100), (255, 0, 0, 255))
        for index in (1, 4):
            target = row['frames'][index]
            file = self.out / target['file']
            image.save(file)
            target.update(sha256=sha(file), changed=arm['changed']+1)
        self.run_audit(False)

    def test_missing_touch(self):
        self.report['rows'][1]['input'].pop(); self.run_audit(False)
    def test_visual_restore_drift(self):
        f=self.frame(6); file=self.out/f['file']
        with Image.open(file) as im: changed=im.convert('RGBA')
        changed.putpixel((100,100),(255,0,0,255)); changed.save(file)
        f['sha256']=sha(file); self.run_audit(False)


if __name__ == '__main__':
    unittest.main()
