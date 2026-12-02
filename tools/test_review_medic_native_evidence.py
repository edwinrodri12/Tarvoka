import struct
import tempfile
import unittest
import zipfile
import zlib
from pathlib import Path

import review_medic_native_evidence as audit


class NativeComparisonTest(unittest.TestCase):
    def setUp(self):
        self.a = {f'other_{i}.png':f'old-{i}' for i in range(299)}
        self.a['v6_infantry_medic_service.png'] = 'old-medic'
        self.b = dict(self.a, **{'v6_infantry_medic_service.png':'new-medic'})
        self.b.update({name:name for name in audit.PHASES})
        self.states = {k:(100, 5, 5, 2, 0, 0) for k in audit.KEYS}

    def check(self):
        return audit.compare((self.a, self.states), (self.b, dict(self.states)))

    def test_valid(self):
        self.assertEqual(self.check()['equal_resource_values'], 960)

    def test_missing_history(self):
        del self.b['other_0.png']
        with self.assertRaisesRegex(ValueError, 'historical'):
            self.check()

    def test_wrong_phase(self):
        self.b['wrong.png'] = self.b.pop('v87_medic_service_15.png')
        with self.assertRaisesRegex(ValueError, 'phase set'):
            self.check()

    def test_duplicate_phase(self):
        self.b['v87_medic_service_15.png'] = self.b['v87_medic_service_50.png']
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            self.check()

    def test_reused_history(self):
        self.b['v87_medic_service_15.png'] = self.a['other_0.png']
        with self.assertRaisesRegex(ValueError, 'reused'):
            self.check()

    def test_nonmedical_change(self):
        self.b['other_0.png'] = 'changed'
        with self.assertRaisesRegex(ValueError, 'non-medical'):
            self.check()

    def test_resource_change(self):
        states = dict(self.states)
        states[next(iter(states))] = (101, 5, 5, 2, 0, 0)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare((self.a, self.states), (self.b, states))

    def test_unchanged_medic(self):
        self.b['v6_infantry_medic_service.png'] = self.a['v6_infantry_medic_service.png']
        with self.assertRaisesRegex(ValueError, 'unchanged'):
            self.check()


class AttentionComparisonTest(unittest.TestCase):
    def setUp(self):
        self.a = {f'other_{i}.png': f'old-{i}' for i in range(300)}
        self.a.update({name: 'baseline-'+name for name in audit.PHASES})
        self.b = dict(self.a)
        self.b.update({name: 'focused-'+name for name in audit.PHASES})
        self.b.update({name: 'profile-'+name for name in audit.ATTENTION_PHASES})
        self.states = {k:(100, 5, 5, 2, 0, 0) for k in audit.KEYS}

    def check(self):
        return audit.compare((self.a, self.states), (self.b, dict(self.states)), 'V88')

    def test_valid_attention(self):
        result = self.check()
        self.assertEqual((result['baseline_frames'], result['candidate_frames'], result['equal_resource_values']), (303, 306, 960))
        self.assertEqual(set(result['changed_medical_pngs']), audit.PHASES)
        self.assertFalse(result['art_approved'])

    def test_reject_unchanged_service_phase(self):
        phase = 'v87_medic_service_50.png'
        self.b[phase] = self.a[phase]
        with self.assertRaisesRegex(ValueError, 'each original'):
            self.check()

    def test_reject_reused_profile(self):
        self.b['v88_medic_attention_50.png'] = self.a['v87_medic_service_50.png']
        with self.assertRaisesRegex(ValueError, 'reused'):
            self.check()

    def test_reject_other_unit_change(self):
        self.b['other_0.png'] = 'changed'
        with self.assertRaisesRegex(ValueError, 'non-medical'):
            self.check()

    def test_reject_wrong_revision(self):
        with self.assertRaisesRegex(ValueError, 'unsupported'):
            audit.compare((self.a, self.states), (self.b, self.states), 'V94')


class FaceComparisonTest(unittest.TestCase):
    def setUp(self):
        self.old = {f'other_{i}.png':str(i) for i in range(309)}
        self.old.update({n:'old-'+n for n in audit.LINEUPS})
        self.old['medic.png'] = 'old-medic'
        self.new = dict(self.old, **{'medic.png':'new-medic'})
        self.new.update({n:'new-'+n for n in audit.FACE_PHASES})
        self.states = {k:(100, 5, 5, 2, 14, 1234) for k in audit.KEYS}
        self.after = {k:tuple(v+d for v,d in zip(row,(720,8,8,4,0,0)))
                      if k.startswith('infantry_medic:') and k.endswith(':13') else row
                      for k,row in self.states.items()}
        self.lineups = {n:'outside-'+n for n in audit.LINEUPS}

    def check(self, other=None):
        return audit.compare((self.old,self.states,self.lineups),
                             (self.new,self.after,self.lineups if other is None else other), 'V91')

    def test_exact_face_delta(self):
        self.new['v15_six_official_front.png'] = 'new-face-in-formation'
        result = self.check()
        self.assertEqual(result['equal_resource_values'], 928)
        self.assertTrue(result['formation_checked'])

    def test_wrong_medical_geometry_budget(self):
        k='infantry_medic:0:13'
        self.after[k]=(821,13,13,6,14,1234)
        with self.assertRaisesRegex(ValueError, 'face resource delta'):
            self.check()

    def test_tactical_resource_change(self):
        self.after['infantry_medic:0:8']=(101,5,5,2,14,1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_wrong_outside_formation(self):
        other=dict(self.lineups)
        other['v15_six_official_front.png']='other-unit-changed'
        with self.assertRaisesRegex(ValueError, 'outside fixed'):
            self.check(other)

    def test_missing_formation(self):
        with self.assertRaisesRegex(ValueError, 'masked lineup'):
            self.check({})

    def test_other_unit_frame(self):
        self.new['other_0.png']='bad'
        with self.assertRaisesRegex(ValueError, 'non-medical'):
            self.check()


class EarComparisonTest(FaceComparisonTest):
    def setUp(self):
        super().setUp()
        self.old = dict(self.new)
        self.new = dict(self.old, **{'medic.png':'integrated-face'})
        self.new.update({n:'new-'+n for n in audit.EAR_PHASES})
        self.states = dict(self.after)
        self.after = {k:tuple(v+d for v,d in zip(row,(552,2,2,0,0,0)))
                      if k.startswith('infantry_medic:') and k.endswith(':13') else row
                      for k,row in self.states.items()}

    def check(self, other=None):
        return audit.compare((self.old,self.states,self.lineups),
                             (self.new,self.after,self.lineups if other is None else other), 'V92')

    def test_exact_face_delta(self):
        self.assertEqual(self.check()['equal_resource_values'],936)


class EarClearanceComparisonTest(EarComparisonTest):
    def setUp(self):
        super().setUp()
        self.old = dict(self.new)
        self.new = dict(self.old, **{'medic.png':'clearance-face'})
        self.new.update({n:'new-'+n for n in audit.CLEARANCE_PHASES})
        # Preserve the exact historical frame count while including all
        # ten tactical renders that the V93 comparison now requires.
        for index, name in enumerate(sorted(audit.TACTICAL)):
            value = self.old.pop(f'other_{index+1}.png')
            self.new.pop(f'other_{index+1}.png')
            self.old[name] = self.new[name] = value
        self.states = dict(self.after)
        self.after = {k:tuple(v+d for v,d in zip(row,(-348,-3,-3,-3,0,0)))
                      if k.startswith('infantry_medic:') and k.endswith(':13') else row
                      for k,row in self.states.items()}

    def check(self, other=None):
        return audit.compare((self.old,self.states,self.lineups),
                             (self.new,self.after,self.lineups if other is None else other), 'V93')

    def test_exact_face_delta(self):
        result = self.check()
        self.assertEqual(result['equal_resource_values'],928)
        self.assertEqual((result['baseline_frames'],result['candidate_frames']), (317,321))
        self.assertEqual(set(result['added_phases']),audit.CLEARANCE_PHASES)
        self.assertTrue(result['formation_checked'])

    def test_tactical_pixels_remain_exact(self):
        self.assertEqual(self.check()['identical_tactical_pngs'], 10)

    def test_reject_tactical_medic_pixel_change(self):
        self.new['v3_tactical_infantry_medic_f0.png'] = 'changed-medic-tactical'
        with self.assertRaisesRegex(ValueError, 'tactical LOD8 PNG changed'):
            self.check()

    def test_reject_missing_tactical_history_even_with_correct_count(self):
        name = 'v3_tactical_infantry_medic_f0.png'
        for frames in (self.old, self.new):
            frames['replacement.png'] = frames.pop(name)
        with self.assertRaisesRegex(ValueError, 'missing tactical LOD8'):
            self.check()

    def test_reject_no_legacy_removal(self):
        self.after['infantry_medic:0:13'] = self.states['infantry_medic:0:13']
        with self.assertRaisesRegex(ValueError, 'face resource delta'):
            self.check()

    def test_reject_duplicate_clearance_control(self):
        self.new['v93_medic_clear_ear_-1.png'] = self.new['v93_medic_legacy_occlusion_-1.png']
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            self.check()

    def test_reject_missing_legacy_control(self):
        del self.new['v93_medic_legacy_occlusion_1.png']
        with self.assertRaisesRegex(ValueError, 'historical'):
            self.check()



def clearance_png(*, block=False, outside=False, alpha=False, level=6, side=-1, lower=True, upper=True):
    """Produce an opaque RGB test frame or a deliberately invalid control."""
    def chunk(kind, data):
        return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
    bpp = 4 if alpha else 3
    base = bytes((20,35,45,255)[:bpp])*840
    rows = []
    for y in range(700):
        row=bytearray(base)
        cx = 410 if side == -1 else 429
        if block and 312<=y<432:
            row[(cx-55)*bpp:(cx+55)*bpp]=bytes((70,80,90,255)[:bpp])*110
        if 317 <= y < 417 and ((y < 367 and upper) or (y >= 367 and lower and not block)):
            for x in range(cx-50,cx+51):
                if 38**2 <= (x-cx)**2+(y-367)**2 <= 48**2 and (not block or y < 345):
                    row[x*bpp:(x+1)*bpp]=bytes((75,190,210,255)[:bpp])
        if outside and y==0:
            row[0]=21
        if alpha and y==0:
            row[3]=0
        rows.append(b'\0'+row)
    ihdr=struct.pack('>IIBBBBB',840,700,8,6 if alpha else 2,0,0,0)
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',ihdr)+chunk(b'IDAT',zlib.compress(b''.join(rows),level))+chunk(b'IEND',b'')


class ClearanceMacroTest(unittest.TestCase):
    def test_localized_control(self):
        for side in (-1, 1):
            with self.subTest(side=side):
                hashes, count = audit.clearance_pair(clearance_png(side=side), clearance_png(block=True,side=side), side)
                self.assertGreaterEqual(count,10000)
                self.assertNotEqual(*hashes)

    def test_recompression_does_not_make_a_valid_control(self):
        with self.assertRaisesRegex(ValueError,'insufficient'):
            audit.clearance_pair(clearance_png(level=0),clearance_png(level=9), -1)

    def test_reject_outside_change(self):
        with self.assertRaisesRegex(ValueError,'outside ear'):
            audit.clearance_pair(clearance_png(),clearance_png(block=True,outside=True), -1)

    def test_reject_transparency(self):
        with self.assertRaisesRegex(ValueError,'transparent'):
            audit.clearance_pair(clearance_png(),clearance_png(block=True,alpha=True), -1)


    def test_reject_swapped_labels(self):
        with self.assertRaisesRegex(ValueError,'clearance ring'):
            audit.clearance_pair(clearance_png(block=True),clearance_png(), -1)

    def test_reject_missing_lower_clear_ring(self):
        with self.assertRaisesRegex(ValueError,'clearance ring'):
            audit.clearance_pair(clearance_png(lower=False),clearance_png(block=True), -1)

    def test_reject_missing_legacy_arc(self):
        with self.assertRaisesRegex(ValueError,'legacy control'):
            audit.clearance_pair(clearance_png(),clearance_png(block=True,upper=False), -1)

    def test_reject_invalid_profile(self):
        with self.assertRaisesRegex(ValueError,'invalid clearance profile'):
            audit.clearance_pair(clearance_png(),clearance_png(block=True), 0)


def v1_png(changes=(), *, transparent=False):
    def chunk(kind, data):
        return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
    rows = [bytearray(bytes((20,35,45,255))*800) for _ in range(640)]
    for x,y in changes:
        rows[y][x*4:x*4+4] = bytes((70,190,210,0 if transparent else 255))
    ihdr = struct.pack('>IIBBBBB',800,640,8,6,0,0,0)
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',ihdr)+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+r for r in rows)))+chunk(b'IEND',b'')


class V1ScopeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base = v1_png()
        cls.medical = v1_png(((356,168),(443,204)))

    def setUp(self):
        self.old = dict.fromkeys(audit.V1_NAMES,self.base)
        self.new = dict(self.old, **{audit.V1_MEDIC:self.medical})

    def test_current_build_head_only(self):
        result = audit.compare_v1_scope(self.old,self.new)
        self.assertEqual(result['frames'],17)
        self.assertEqual(result['identical_nonmedical_pngs'],16)
        self.assertEqual(result['medical_head_changed_pixels'],2)
        self.assertFalse(result['historic_v1_viewer_certified'])

    def test_reject_other_role(self):
        self.new['infantry_line_f0.png'] = self.medical
        with self.assertRaisesRegex(ValueError,'non-medical V1'):
            audit.compare_v1_scope(self.old,self.new)

    def test_reject_outside_head(self):
        self.new[audit.V1_MEDIC] = v1_png(((356,168),(347,168)))
        with self.assertRaisesRegex(ValueError,'outside medical head'):
            audit.compare_v1_scope(self.old,self.new)

    def test_reject_transparent_head(self):
        self.new[audit.V1_MEDIC] = v1_png(((356,168),),transparent=True)
        with self.assertRaisesRegex(ValueError,'transparent'):
            audit.compare_v1_scope(self.old,self.new)

    def test_reject_unchanged_head(self):
        self.new[audit.V1_MEDIC] = self.base
        with self.assertRaisesRegex(ValueError,'medical head unchanged'):
            audit.compare_v1_scope(self.old,self.new)

    def test_read_exact_archive_set(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'frames.zip'
            with zipfile.ZipFile(path,'w') as z:
                for name, data in self.old.items():
                    z.writestr(audit.V1_PREFIX+name,data)
            self.assertEqual(audit.v1_frames(path),self.old)
            with zipfile.ZipFile(path,'a') as z:
                z.writestr(audit.V1_PREFIX+'unexpected.png',self.base)
            with self.assertRaisesRegex(ValueError,'wrong V1 harness frame set'):
                audit.v1_frames(path)


if __name__ == '__main__':
    unittest.main()
