import copy
import io
import json
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path

from PIL import Image

import review_infantry_native_evidence as audit


def fixture_metrics():
    models = {}
    for key in audit.EXPECTED:
        role, faction, lod = key.split(':')
        models[key] = dict(zip(audit.FIELDS, (100, 10, 10, 5, 0, 0)),
                           role=role, faction=int(faction), lod=int(lod))
    return {'schema': 1, 'configurations': len(models), 'models': models}


def png(blank=False):
    img = Image.new('RGB', (20, 20), 'black')
    if not blank:
        img.paste('white', (5, 5, 15, 15))
    stream = io.BytesIO()
    img.save(stream, format='PNG')
    return stream.getvalue()


class NativeAuditTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / 'evidence.zip'
        self.metrics = fixture_metrics()
        self.image = png()
        self.files = {name: self.image for name in audit.MACROS}
        self.files.update({f'infantry-v2/test-{i}.png': self.image for i in range(296)})
        self.files.update({f'other/test-{i}.png': self.image for i in range(165)})

    def archive(self, duplicate=False):
        with zipfile.ZipFile(self.path, 'w', zipfile.ZIP_DEFLATED) as z:
            z.writestr(audit.METRICS, json.dumps(self.metrics))
            for name, data in self.files.items():
                z.writestr(name, data)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore', UserWarning)
                    z.writestr(audit.MACROS[0], self.image)
        return self.path

    def test_real_contract(self):
        evidence = audit.inspect(self.archive())
        report = audit.compare(evidence, evidence)
        self.assertEqual(report['configurations'], 160)
        self.assertEqual(report['candidate_png'], 465)
        self.assertEqual(report['resource_changes'], [])
        self.assertEqual(report['changed_image_count'], 0)

    def test_current_profile_keeps_strict_separate_contract(self):
        self.metrics.update(capture_profile="current-native-v1", factory="UnitModels3D.build",
                            source_commit="a" * 40)
        self.files = {name: self.image for name in audit.CURRENT_V2_NAMES}
        for folder, count in audit.CURRENT_COUNTS.items():
            if folder != "infantry-v2":
                self.files.update({f"{folder}/test-{i}.png": self.image for i in range(count)})
        evidence = audit.inspect(self.archive(), "current-native-v1")
        self.assertEqual(len(evidence["images"]), 199)
        self.assertEqual(len(evidence["models"]), 160)
        self.assertEqual(evidence["source_commit"], "a" * 40)
        self.assertIsNone(evidence['part_groups'])
        self.assertFalse(audit.resource_summary(evidence)['part_breakdown_available'])
        self.metrics['part_receipt_version'] = 1
        for row in self.metrics['models'].values():
            row['visible_part_groups'] = {'armor': {'mesh_count': 10, 'triangles': 100}}
        measured = audit.inspect(self.archive(), "current-native-v1")
        self.assertEqual(len(measured['part_groups']), 160)
        self.assertTrue(audit.resource_summary(measured)['part_breakdown_available'])
        self.assertEqual(audit.resource_summary(measured)['roles']['line']['largest_visible_part_groups']['lod8'][0]['part'], 'armor')
        with self.assertRaisesRegex(ValueError, 'medical macro'):
            audit.inspect(self.archive())
        before = copy.deepcopy(evidence)
        before["profile"] = "legacy"
        with self.assertRaisesRegex(ValueError, 'different evidence profiles'):
            audit.compare(before, evidence)
        name = "infantry-v2/v3_tactical_line_f0.png"
        self.files["infantry-v2/incorrect.png"] = self.files.pop(name)
        with self.assertRaisesRegex(ValueError, 'role/faction/LOD'):
            audit.inspect(self.archive(), "current-native-v1")
        self.files[name] = self.files.pop("infantry-v2/incorrect.png")
        self.metrics["source_commit"] = "bad"
        with self.assertRaisesRegex(ValueError, 'evidence identity'):
            audit.inspect(self.archive(), "current-native-v1")
        self.metrics["source_commit"] = "a" * 40
        del self.files["engineer-v17/test-0.png"]
        with self.assertRaisesRegex(ValueError, 'capture coverage'):
            audit.inspect(self.archive(), "current-native-v1")

    def test_resource_summary_pairs_same_faction_and_ranks_tactical_cost(self):
        evidence = audit.inspect(self.archive())
        for faction in range(8):
            evidence['models'][f'line:{faction}:8']['visible_triangles'] = 50 + faction
            evidence['models'][f'line:{faction}:13']['visible_triangles'] = 100 + faction*2
        evidence['models']['infantry_engineer:4:8']['visible_triangles'] = 120
        evidence['models']['infantry_engineer:4:8']['active_material_resources'] = 6
        result = audit.resource_summary(evidence)
        self.assertEqual(result['configurations'], 160)
        self.assertEqual(len(result['roles']), 10)
        self.assertEqual(result['roles']['line']['triangle_reduction_percent'], {'min':50.0,'median':50.0,'max':50.0})
        self.assertEqual(result['roles']['line']['triangle_nonreduced_factions'], [])
        self.assertEqual(result['roles']['infantry_engineer']['triangle_nonreduced_factions'], list(range(8)))
        self.assertEqual(result['roles']['infantry_engineer']['metrics']['active_material_resources']['lod8_higher_factions'], [4])
        self.assertEqual(result['core_lod8_triangle_cost_order'][0], 'infantry_engineer')
        self.assertEqual(result['core_lod8_triangle_cost_order'][-1], 'line')
        self.assertEqual(set(result['core_lod8_triangle_cost_order']), set(audit.CORE_ROLES))
        self.assertEqual(set(result['archived_lod8_triangle_cost_order']), set(audit.ROLES)-set(audit.CORE_ROLES))
        self.assertEqual(result['metrics_sha256'], evidence['metrics_sha256'])
        recompressed = copy.deepcopy(evidence)
        recompressed['archive_sha256'] = 'different-zip-encoding'
        recompressed['images'] = dict(reversed(list(recompressed['images'].items())))
        self.assertEqual(audit.resource_summary(recompressed), result)
        recompressed['images'][audit.MACROS[0]]['sha256'] = 'changed-image'
        self.assertNotEqual(audit.resource_summary(recompressed)['image_set_sha256'], result['image_set_sha256'])
        self.assertIn('not FPS', result['measurement_scope'])
        del evidence['models']['line:0:8']
        with self.assertRaisesRegex(ValueError, 'incomplete family summary'):
            audit.resource_summary(evidence)

    def test_part_receipts_require_exact_totals_and_rank_real_groups(self):
        doc = copy.deepcopy(self.metrics)
        models = audit.receipt(json.dumps(doc))
        self.assertIsNone(audit.part_receipts(doc, models))
        doc['part_receipt_version'] = 1
        for row in doc['models'].values():
            row['visible_part_groups'] = {'armor': {'mesh_count': 6, 'triangles': 70},
                                          'hardware': {'mesh_count': 4, 'triangles': 30}}
        parts = audit.part_receipts(doc, models)
        self.assertEqual(len(parts), 160)
        evidence = audit.inspect(self.archive())
        evidence['part_groups'] = parts
        summary = audit.resource_summary(evidence)
        self.assertTrue(summary['part_breakdown_available'])
        self.assertEqual(summary['roles']['line']['largest_visible_part_groups']['lod8'][0]['part'], 'armor')
        self.assertEqual(summary['roles']['line']['largest_visible_part_groups']['lod8'][0]['triangles']['max'], 70)
        key = 'line:0:8'
        doc['models'][key]['visible_part_groups']['armor']['triangles'] -= 1
        with self.assertRaisesRegex(ValueError, 'part receipt totals differ'):
            audit.part_receipts(doc, models)
        doc['models'][key]['visible_part_groups']['armor']['triangles'] += 1
        doc['models'][key]['visible_part_groups']['armor']['mesh_count'] = True
        with self.assertRaisesRegex(ValueError, 'invalid part receipt'):
            audit.part_receipts(doc, models)

    def test_archive_coverage(self):
        del self.files[audit.MACROS[0]]
        with self.assertRaisesRegex(ValueError, 'required medical macro'):
            audit.inspect(self.archive())
        self.files[audit.MACROS[0]] = self.image
        del self.files['other/test-0.png']
        with self.assertRaisesRegex(ValueError, 'image coverage'):
            audit.inspect(self.archive())

    def test_duplicate_and_unsafe_archive_paths(self):
        with self.assertRaisesRegex(ValueError, 'duplicate archive'):
            audit.inspect(self.archive(duplicate=True))
        self.files['../unsafe.png'] = self.image
        with self.assertRaisesRegex(ValueError, 'unsafe archive'):
            audit.inspect(self.archive())

    def test_png_corruption_and_blank(self):
        with self.assertRaisesRegex(ValueError, 'blank'):
            audit.image_evidence(png(blank=True), 'blank.png')
        with self.assertRaises((OSError, SyntaxError, ValueError)):
            audit.image_evidence(self.image[:40], 'corrupt.png')

    def test_transparent_colored_pixels_cannot_pass(self):
        with Image.open(io.BytesIO(self.image)) as original:
            for alpha in (0, 128):
                img = original.convert('RGBA')
                img.putalpha(alpha)
                stream = io.BytesIO()
                img.save(stream, format='PNG')
                with self.subTest(alpha=alpha), self.assertRaisesRegex(ValueError, 'nonopaque'):
                    audit.image_evidence(stream.getvalue(), 'transparent.png')

    def test_metrics_identity_and_types(self):
        key = 'infantry_medic:0:13'
        for field, value in [('lod', 8), ('faction', True), ('visible_triangles', True),
                             ('visible_meshes', 0), ('decoded_texture_bytes', -1)]:
            doc = copy.deepcopy(self.metrics)
            doc['models'][key][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                audit.receipt(json.dumps(doc))
        del self.metrics['models'][key]
        with self.assertRaisesRegex(ValueError, 'configurations'):
            audit.receipt(json.dumps(self.metrics))
        with self.assertRaisesRegex(ValueError, 'duplicate JSON key'):
            audit.receipt('{"schema":1,"schema":1}')

    def test_scoped_resources(self):
        before = audit.inspect(self.archive())
        after = copy.deepcopy(before)
        after['models']['infantry_medic:3:13']['visible_triangles'] += 1
        with self.assertRaisesRegex(ValueError, 'resource drift'):
            audit.compare(before, after)
        self.assertEqual(len(audit.compare(before, after, True)['resource_changes']), 1)
        after['models']['infantry_medic:3:8']['visible_triangles'] += 1
        with self.assertRaisesRegex(ValueError, 'resource drift'):
            audit.compare(before, after, True)

    def test_exact_engineer_accessory_scope(self):
        self.metrics.update(capture_profile="current-native-v1", factory="UnitModels3D.build",
                            source_commit="a" * 40, part_receipt_version=1)
        self.files = {name: self.image for name in audit.CURRENT_V2_NAMES}
        for folder, count in audit.CURRENT_COUNTS.items():
            if folder != "infantry-v2":
                self.files.update({f"{folder}/test-{i}.png": self.image for i in range(count)})
        for row in self.metrics['models'].values():
            row['visible_part_groups'] = {'other': {'mesh_count': 10, 'triangles': 100}}
        parts = {f'{prefix}_{side}': triangles for prefix, triangles in (
            ('V2_OrejeraMoldeada', 168), ('V7_PunteraBotaReforzada', 168),
            ('V7_ProteccionOido', 216), ('V9_CubiertaAuricularPerfil', 216))
            for side in (-1, 1)}
        for faction in range(8):
            row = self.metrics['models'][f'infantry_engineer:{faction}:8']
            row.update(visible_triangles=33548, visible_meshes=226, visible_surfaces=226)
            row['visible_part_groups'] = {label: {'mesh_count': 1, 'triangles': 252}
                                          for label in parts}
            row['visible_part_groups']['other'] = {'mesh_count': 218, 'triangles': 31532}
        before = audit.inspect(self.archive(), "current-native-v1")
        self.metrics['source_commit'] = "b" * 40
        for faction in range(8):
            row = self.metrics['models'][f'infantry_engineer:{faction}:8']
            row['visible_triangles'] = 33068
            for label, count in parts.items():
                row['visible_part_groups'][label]['triangles'] = count
        after = audit.inspect(self.archive(), "current-native-v1")
        report = audit.engineer_lod8_delta(before, after)
        self.assertEqual(report['unchanged_metrics'], 952)
        self.assertEqual(len(report['component_changes']), 64)
        self.assertEqual(report['saved_triangles_per_model'], 480)
        self.assertEqual(report['capture_count'], 199)
        with self.assertRaisesRegex(ValueError, 'resource drift'):
            audit.compare(before, after)
        controls = [
            ('hero resource drift', lambda x: x['models']['infantry_engineer:0:13'].__setitem__('visible_triangles', 1)),
            ('other role drift', lambda x: x['models']['line:0:8'].__setitem__('visible_meshes', 1)),
            ('wrong reduction', lambda x: x['models']['infantry_engineer:0:8'].__setitem__('visible_triangles', 33069)),
            ('wrong component', lambda x: x['part_groups']['infantry_engineer:0:8']['V2_OrejeraMoldeada_-1'].__setitem__('triangles', 169)),
            ('unexpected component drift', lambda x: x['part_groups']['infantry_engineer:0:8']['other'].__setitem__('triangles', 31531)),
            ('missing group receipt', lambda x: x['part_groups'].pop('line:0:8')),
            ('missing image', lambda x: x['images'].pop(next(iter(x['images'])))),
            ('legacy profile', lambda x: x.__setitem__('profile', 'legacy')),
        ]
        for name, change in controls:
            altered = copy.deepcopy(after)
            change(altered)
            with self.subTest(name=name), self.assertRaises(ValueError):
                audit.engineer_lod8_delta(before, altered)

    def test_pixel_delta_distinguishes_encoding_from_visual_change(self):
        with Image.open(io.BytesIO(self.image)) as original:
            stream = io.BytesIO()
            original.save(stream, format='PNG', compress_level=0)
            self.assertNotEqual(self.image, stream.getvalue())
            self.assertEqual(audit.pixel_delta(self.image, stream.getvalue())['changed_pixels'], 0)
            changed = original.copy()
            changed.putpixel((2, 3), (1, 20, 0))
            stream = io.BytesIO()
            changed.save(stream, format='PNG')
        delta = audit.pixel_delta(self.image, stream.getvalue())
        self.assertEqual(delta['changed_pixels'], 1)
        self.assertEqual(delta['bounds'], (2, 3, 3, 4))
        self.assertEqual(delta['max_channel_delta'], 20)
        self.assertAlmostEqual(delta['mean_absolute_channel_delta'], 21 / 1200)

    def test_visual_scope_reports_and_optionally_rejects_outside_changes(self):
        before_path = self.archive()
        before = audit.inspect(before_path)
        self.path = before_path.with_name('candidate.zip')
        with Image.open(io.BytesIO(self.image)) as original:
            original.putpixel((2, 3), (30, 0, 0))
            stream = io.BytesIO()
            original.save(stream, format='PNG')
        self.files[audit.MACROS[0]] = stream.getvalue()
        self.files['other/test-0.png'] = stream.getvalue()
        after_path = self.archive()
        after = audit.inspect(after_path)
        report = audit.visual_scope(before_path, after_path, before, after)
        self.assertEqual(report['medical_named_changes'], 1)
        self.assertEqual(report['other_images'][0]['changed_pixels'], 1)
        self.assertEqual(report['family_composites'], [])
        self.assertEqual(audit.visual_scope(before_path, after_path, before, after, 1), report)
        with self.assertRaisesRegex(ValueError, 'outside medical scope'):
            audit.visual_scope(before_path, after_path, before, after, 0)

    def test_missing_or_resized_capture(self):
        before = audit.inspect(self.archive())
        after = copy.deepcopy(before)
        name = audit.MACROS[0]
        del after['images'][name]
        with self.assertRaisesRegex(ValueError, 'missing baseline images'):
            audit.compare(before, after)
        after['images'][name] = dict(before['images'][name], size=[21, 20])
        with self.assertRaisesRegex(ValueError, 'changed capture dimensions'):
            audit.compare(before, after)


if __name__ == '__main__':
    unittest.main()
