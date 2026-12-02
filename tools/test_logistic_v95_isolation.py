import copy
import unittest
from unittest.mock import patch
import logistic_v95_isolation as audit


def signatures():
    models = {}
    for key in audit.KEYS:
        parts = {'root': 'a'*64, **{f'root/{i}:part': 'a'*64 for i in range(20)}}
        if key.startswith('infantry_logistic:') and key.endswith(':13'):
            parts.update({f'root/{i+20}:{name}': 'a'*64 for i, name in enumerate(sorted(audit.CANTEENS))})
        models[key] = parts
    return {'schema': 1, 'models': models}


class IsolationTest(unittest.TestCase):
    def setUp(self):
        self.old = signatures()
        self.new = copy.deepcopy(self.old)
        for parts in self.new['models'].values():
            for path in parts:
                if path.rsplit(':', 1)[-1] in audit.CANTEENS:
                    parts[path] = 'b'*64

    def test_exact_changes(self):
        result = audit.verify_signatures(self.old, self.new)
        self.assertEqual(result['configurations'], 160)
        self.assertEqual(len(result['changed_nodes']), 16)
        self.assertEqual(result['unchanged_nodes'], 3360)

    def test_other_model_hash_change(self):
        self.new['models']['infantry_medic:0:13']['root/0:part'] = 'b'*64
        with self.assertRaisesRegex(ValueError, 'non-target native'):
            audit.verify_signatures(self.old, self.new)

    def test_lod8_change(self):
        self.new['models']['infantry_logistic:0:8']['root'] = 'b'*64
        with self.assertRaisesRegex(ValueError, 'non-target native'):
            audit.verify_signatures(self.old, self.new)

    def test_node_added(self):
        self.new['models']['line:0:8']['root/21:extra'] = 'b'*64
        with self.assertRaisesRegex(ValueError, 'node topology'):
            audit.verify_signatures(self.old, self.new)

    def test_unchanged_canteen_rejected(self):
        key = 'infantry_logistic:0:13'
        self.new['models'][key] = self.old['models'][key]
        with self.assertRaisesRegex(ValueError, 'missing canteen change'):
            audit.verify_signatures(self.old, self.new)

    def test_missing_model(self):
        self.new['models'].pop('line:0:8')
        with self.assertRaisesRegex(ValueError, 'configurations'):
            audit.verify_signatures(self.old, self.new)

    def test_unknown_raster_rejected_even_with_exact_geometry(self):
        with patch.object(audit, 'pair_digest', return_value={'pairs': 287, 'changed_pairs': 131, 'sha256': '0'*64}):
            with self.assertRaisesRegex(ValueError, 'unrecognized V95'):
                audit.verify_exact_pair(None, None, self.old, self.new)

    def test_pinned_raster_requires_valid_native_geometry(self):
        exact = {'pairs': 287, 'changed_pairs': 131, 'sha256': audit.PAIR_SHA256}
        with patch.object(audit, 'pair_digest', return_value=exact):
            self.assertEqual(audit.verify_exact_pair(None, None, self.old, self.new)['exact_observed_rgb_pairs'], exact)
            self.new['models']['line:0:8']['root'] = 'b'*64
            with self.assertRaisesRegex(ValueError, 'non-target native'):
                audit.verify_exact_pair(None, None, self.old, self.new)

    def test_rgb_digest_ignores_only_target_not_tactical(self):
        lineups = {n: 'a' for n in audit.LINEUPS}
        frames = {'v3_tactical_infantry_logistic_f0.png': 'a', 'infantry_logistic.png': 'a', **lineups}
        old = (frames, {}, lineups, {audit.LEGACY_TARGET: 'a', 'other.png': 'a'})
        new = copy.deepcopy(old)
        original = audit.pair_digest(old, new)
        new[0]['infantry_logistic.png'] = 'b'
        self.assertEqual(audit.pair_digest(old, new), original)
        new[0]['v3_tactical_infantry_logistic_f0.png'] = 'b'
        self.assertNotEqual(audit.pair_digest(old, new), original)


if __name__ == '__main__':
    unittest.main()
