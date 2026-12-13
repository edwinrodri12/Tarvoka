import json
import tempfile
import unittest
import warnings
from pathlib import Path
from zipfile import ZipFile

from android_lifecycle_diagnostics import APK, PACKAGE, STAGES, compare, compare_revisions, summarize


def fixture(mode):
    files = {'network-mode.txt': mode, 'requested-cycles.txt': '3', 'source_commit.txt': 'a'*40,
             'apk.sha256': 'b'*64+'  '+APK, 'device-qemu.txt': '1\n0', 'device-sdk.txt': '33',
             'device-abis.txt': 'x86_64,x86'}
    for i, stage in enumerate(STAGES):
        pid = '200' if i == 4 else '100'
        epoch = 2000 if i == 4 else 1000
        frames = 2 if i == 4 else 3+i
        files[stage+'-pid.txt'] = pid
        files[stage+'-meminfo.txt'] = (f'** MEMINFO in pid {pid} [{PACKAGE}] **\n'
            f' Native Heap 100 90 0 3 130 200 {120+i} 70\n'
            f' TOTAL PSS: {200+i} TOTAL RSS: 300 TOTAL SWAP PSS: 5\n')
        files[stage+'-gfxinfo.txt'] = (f'** Graphics info for pid {pid} [{PACKAGE}] **\n'
            f'Stats since: {epoch}ns\nTotal frames rendered: {frames}\nJanky frames: 2 (50.00%)\n')
        files[stage+'-readiness.json'] = json.dumps(dict(stage=stage.split('/')[-1], expected_pid=pid,
            status='PASS', samples=[dict(status='READY', consecutive=1, elapsed_seconds=1),
                                    dict(status='READY', consecutive=2, elapsed_seconds=2)]))
    return files


class DiagnosticsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def archive(self, files, name='fixture', duplicate=False):
        path = self.root/(name+'.zip')
        with ZipFile(path, 'w') as z:
            for key, value in files.items():
                z.writestr(key, value)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore', UserWarning)
                    z.writestr('network-mode.txt', 'normal')
        return path

    def test_valid_pair_and_cold_reset(self):
        result = compare(self.archive(fixture('normal'), 'n'), self.archive(fixture('offline'), 'o'))
        for mode in ('normal', 'offline'):
            row = result[mode]
            self.assertEqual(row['resume_native_alloc_change_kib'], 2)
            self.assertEqual(row['resume_pss_change_kib'], 2)
            self.assertEqual(row['resume_peak_swap_pss_kib'], 5)
            self.assertEqual(row['stages'][1]['android_ui_interval'], dict(frames=1, janky_frames=0))
            self.assertNotIn('android_ui_interval', row['stages'][-1])
            self.assertEqual(len(row['archive_sha256']), 64)

    def test_revision_delta_uses_same_stage_and_mode(self):
        old = compare(self.archive(fixture('normal'), 'n'), self.archive(fixture('offline'), 'o'))
        files = fixture('normal')
        files['launch-meminfo.txt'] = files['launch-meminfo.txt'].replace('TOTAL PSS: 200', 'TOTAL PSS: 220')
        new = compare(self.archive(files, 'new'), self.archive(fixture('offline'), 'o'))
        delta = compare_revisions(old, new)
        self.assertEqual(delta['normal']['stages'][0]['pss_kib'], 20)
        self.assertEqual(delta['offline']['stages'][0]['pss_kib'], 0)
        self.assertEqual(delta['normal']['stages'][1]['readiness_seconds'], 0)
        self.assertNotIn('android_ui_frames', delta['normal']['stages'][0])
        self.assertEqual(delta['normal']['reference_apk_sha256'], 'b'*64)
        new['normal']['stages'].reverse()
        with self.assertRaisesRegex(ValueError, 'stage inventory'):
            compare_revisions(old, new)

    def test_build_and_mode_mismatch(self):
        n = self.archive(fixture('normal'), 'n')
        for field, value in [('source_commit.txt', 'c'*40), ('apk.sha256', 'c'*64+'  '+APK), ('network-mode.txt', 'normal')]:
            with self.subTest(field=field):
                files = fixture('offline'); files[field] = value
                with self.assertRaises(ValueError):
                    compare(n, self.archive(files, 'o'))

    def test_wrong_process_and_ambiguous_fields(self):
        stage = STAGES[2]
        for field, transform in [('-meminfo.txt', lambda s: s.replace('pid 100', 'pid 999')),
                                 ('-gfxinfo.txt', lambda s: s.replace(PACKAGE, 'other.package')),
                                 ('-meminfo.txt', lambda s: s+s),
                                 ('-gfxinfo.txt', lambda s: s.replace('Janky frames: 2', 'Janky frames: 20'))]:
            with self.subTest(field=field):
                files = fixture('normal'); files[stage+field] = transform(files[stage+field])
                with self.assertRaises(ValueError):
                    summarize(self.archive(files))

    def test_counter_reset_is_not_negative_interval(self):
        files = fixture('normal'); key = STAGES[2]+'-gfxinfo.txt'
        files[key] = files[key].replace('Total frames rendered: 5', 'Total frames rendered: 2')
        with self.assertRaisesRegex(ValueError, 'cumulative'):
            summarize(self.archive(files))
        files[key] = files[key].replace('1000ns', '9999ns')
        files[STAGES[3]+'-gfxinfo.txt'] = files[STAGES[3]+'-gfxinfo.txt'].replace('1000ns', '9999ns')
        self.assertNotIn('android_ui_interval', summarize(self.archive(files))['stages'][2])

    def test_invalid_readiness_and_emulator(self):
        for field, value in [('device-sdk.txt', '34'), ('device-qemu.txt', '0'),
                             ('device-abis.txt', 'arm64-v8a'), ('requested-cycles.txt', '1')]:
            files = fixture('normal'); files[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                summarize(self.archive(files))
        for field, value in [('status', 'FAIL'), ('expected_pid', '999'), ('samples', []), ('samples', [None,None])]:
            files = fixture('normal'); key = 'launch-readiness.json'
            trace = json.loads(files[key]); trace[field] = value; files[key] = json.dumps(trace)
            with self.subTest(field=field), self.assertRaises(ValueError):
                summarize(self.archive(files))

    def test_duplicate_or_missing_members(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            summarize(self.archive(fixture('normal'), duplicate=True))
        files = fixture('normal'); del files['launch-meminfo.txt']
        with self.assertRaises(KeyError):
            summarize(self.archive(files))


if __name__ == '__main__':
    unittest.main(verbosity=2)
