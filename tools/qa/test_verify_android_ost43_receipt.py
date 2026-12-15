#!/usr/bin/env python3
import copy
import unittest
from verify_android_ost43_receipt import verify


class AndroidAudioReceipt(unittest.TestCase):
    def setUp(self):
        audible = {'frames': 8192, 'peak': 0.12, 'rms': 0.03}
        silent = {'frames': 8192, 'peak': 0, 'rms': 0}
        phases = ['battle', 'intro', 'manual_pause']
        self.receipt = {'status': 'PASS', 'failures': [], 'runtime_os': 'Android', 'android_feature': True,
                        'notification_source': 'android_os', 'physical_phone': False, 'asset_mode': 'originals',
                        'master_silent': silent, 'results': [dict(phase=p, before=copy.copy(silent if p == 'manual_pause' else audible),
                                                                 after=copy.copy(silent if p == 'manual_pause' else audible), position_difference=0.1) for p in phases]}
        self.events = [f'OST43_ANDROID_{e} {p}' for p in phases for e in ('READY', 'PAUSE', 'RESUMED')]

    def test_accept(self):
        self.assertTrue(verify(self.receipt, 'originals', self.events))
        self.receipt['asset_mode'] = 'fixtures'
        self.assertTrue(verify(self.receipt, 'fixtures', self.events))

    def test_reject_simulation(self):
        self.receipt['runtime_os'] = 'Linux'
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)

    def test_reject_fixture_as_master(self):
        self.receipt['asset_mode'] = 'fixtures'
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)

    def test_reject_missing_phase_or_event(self):
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events[:-1])
        self.receipt['results'].pop()
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)

    def test_reject_bad_pcm(self):
        for bad in ({'peak': 1.0}, {'rms': 0}, {'frames': 0}, {'peak': float('nan')}):
            r = copy.deepcopy(self.receipt)
            r['results'][0]['after'].update(bad)
            with self.assertRaises(ValueError):
                verify(r, 'originals', self.events)
        self.receipt['results'][2]['after']['peak'] = 0.5
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)

    def test_reject_drift_and_failure(self):
        self.receipt['results'][0]['position_difference'] = 5.0
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)
        self.receipt['failures'] = ['late callback']
        with self.assertRaises(ValueError):
            verify(self.receipt, 'originals', self.events)


if __name__ == '__main__':
    unittest.main()
