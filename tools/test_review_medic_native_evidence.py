import unittest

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


if __name__ == '__main__':
    unittest.main()
