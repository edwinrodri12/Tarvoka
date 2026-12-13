import copy
import unittest
from unittest.mock import MagicMock

from projection_worker import view_match

MATCH = '00000000-0000-0000-0000-000000000001'
ACTOR = '00000000-0000-0000-0000-000000000002'


class ProjectionTests(unittest.TestCase):
    def setUp(self):
        self.store, self.engine = MagicMock(), MagicMock()
        self.store.load.return_value = {'ok': True, 'code': 'ready', 'seat': 0, 'revision': 4,
                                        'ruleset': 'v1', 'snapshot': 'private'}
        self.view = {'version': 1, 'revision': 4, 'active_seat': 0, 'winner': -1,
                     'terrain': [['unknown'] * 10 for _ in range(8)],
                     'fog': [['unknown'] * 10 for _ in range(8)],
                     'units': [{'id': 'a', 'faction': 0, 'hp': 10, 'pos': [0, 0], 'role': 'line'}]}
        self.view['terrain'][0][0] = 'plain'
        self.view['fog'][0][0] = 'visible'
        self.engine.view.return_value = {'ok': True, 'view': self.view}

    def call(self):
        return view_match(self.store, self.engine, match_id=MATCH, actor_id=ACTOR, ruleset='v1')

    def test_scoped_view(self):
        self.assertEqual(self.call(), {'ok': True, 'view': self.view})
        self.store.load.assert_called_once_with(MATCH, ACTOR)
        self.engine.view.assert_called_once_with('private', 0, 4)

    def test_nonmember(self):
        self.store.load.return_value = {'ok': False, 'code': 'unavailable', 'snapshot': 'secret'}
        self.assertEqual(self.call(), {'ok': False, 'code': 'unavailable'})
        self.engine.view.assert_not_called()

    def test_wrong_ruleset(self):
        self.store.load.return_value['ruleset'] = 'old'
        self.assertEqual(self.call(), {'ok': False, 'code': 'ruleset_mismatch'})
        self.engine.view.assert_not_called()

    def test_reject_extra_top_level(self):
        self.engine.view.return_value['snapshot'] = 'secret'
        self.assertFalse(self.call()['ok'])

    def test_reject_extra_nested_keys(self):
        self.view['units'][0]['private_stats'] = 'secret'
        self.assertFalse(self.call()['ok'])

    def test_reject_hidden_enemy(self):
        self.view['units'].append({'id': 'b', 'faction': 1, 'hp': 10, 'pos': [9, 7], 'role': 'line'})
        self.assertFalse(self.call()['ok'])

    def test_reject_unknown_tile_leak(self):
        self.view['terrain'][7][9] = 'forest'
        self.assertFalse(self.call()['ok'])

    def test_reject_bad_revision_and_types(self):
        for revision in (3, True, 4.0):
            self.view['revision'] = revision
            self.assertFalse(self.call()['ok'])

    def test_exception_no_private_diagnostics(self):
        self.engine.view.side_effect = RuntimeError('secret')
        self.assertEqual(self.call(), {'ok': False, 'code': 'unavailable'})

    def test_visible_enemy_and_credits(self):
        self.view['terrain'][0][1] = 'road'
        self.view['fog'][0][1] = 'visible'
        self.view['units'].append({'id': 'b', 'faction': 1, 'hp': 8, 'pos': [1, 0], 'role': 'line'})
        self.view['own_credits'] = 300
        self.assertTrue(self.call()['ok'])


if __name__ == '__main__':
    unittest.main(verbosity=2)
