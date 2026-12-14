import copy
import unittest
from review_m02_control_trace import ACTIONS, EXPECTED_STATES, audit


def fixture():
    reports, trace = [], []
    for alias, touch in [('m02', False), ('lancha_misilera', True)]:
        serial = 0
        for i, key in enumerate(ACTIONS):
            stage, lod = EXPECTED_STATES.get(i, (0, 13))
            trace.append(dict(key=key, touch=touch, attempt=0, result='confirmed', before=serial,
                              after=dict(serial=serial+1, action=key), stage=stage, lod=lod))
            serial += 1
        reports.append(dict(alias=alias, touch=touch, entry={'last': {'serial': 0}},
                            repaired={'last': {'serial': serial, 'action': 'damage_0'}}))
    return dict(reports=reports, trace=trace)


class TraceTests(unittest.TestCase):
    def test_valid(self):
        self.assertEqual([x['confirmed'] for x in audit(fixture())['cases']], [13, 13])

    def test_missed_then_confirmed(self):
        r = fixture()
        first = copy.deepcopy(r['trace'][0])
        first.update(result='missed', after={'serial': 0, 'action': ''})
        r['trace'][0]['attempt'] = 1
        r['trace'].insert(0, first)
        self.assertEqual(audit(r)['cases'][0]['missed_attempts'], 1)

    def reject(self, mutate, message):
        r = fixture()
        mutate(r)
        with self.assertRaisesRegex(ValueError, message):
            audit(r)

    def test_wrong_action(self):
        self.reject(lambda r: r['trace'][5]['after'].update(action='damage_1'), 'bad acknowledgement')

    def test_duplicate_serial(self):
        self.reject(lambda r: r['trace'][5]['after'].update(serial=7), 'bad acknowledgement')

    def test_wrong_state(self):
        self.reject(lambda r: r['trace'][5].update(stage=1), 'wrong native state')

    def test_lost_row(self):
        self.reject(lambda r: r['trace'].pop(), 'missing action')

    def test_extra_row(self):
        self.reject(lambda r: r['trace'].append(r['trace'][-1]), 'unexpected extra')

    def test_gap(self):
        self.reject(lambda r: r['trace'][6].update(before=8), 'serial continuity')

    def test_wrong_touch_case(self):
        self.reject(lambda r: r['trace'][13].update(touch=False), 'wrong action order')

    def test_invalid_final(self):
        self.reject(lambda r: r['reports'][0]['repaired']['last'].update(serial=12), 'final action receipt')

    def test_missed_with_action(self):
        self.reject(lambda r: r['trace'][0].update(result='missed'), 'missed click changed serial')


if __name__ == '__main__':
    unittest.main(verbosity=2)
