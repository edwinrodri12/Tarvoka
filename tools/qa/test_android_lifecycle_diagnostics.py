import hashlib
from copy import deepcopy
import json
import tempfile
import unittest
import warnings
from pathlib import Path
from zipfile import ZipFile

from android_lifecycle_diagnostics import (APK, PACKAGE, STAGES, NETWORK_STAGES, BACK_NETWORK_STAGES,
    MANIFEST_REQUIRED, compare, compare_revisions, sha256, summarize, verify_apk_archive, verify_build_evidence)


def add_network(files, stages):
    for stage in stages:
        files[stage+'-airplane.txt'] = 'enabled'
        files[stage+'-wifi.txt'] = '0'
        files[stage+'-connectivity.txt'] = 'NetworkProviders for:\n  Active default network: none\n'


def fixture(mode):
    files = {'network-mode.txt': mode, 'requested-cycles.txt': '3', 'source_commit.txt': 'a'*40,
             'apk.sha256': 'b'*64+'  '+APK, 'device-qemu.txt': '1\n0', 'device-sdk.txt': '33',
             'device-abis.txt': 'x86_64,x86', 'main-source.sha256': ''.join('a'*64+'  '+name+'\n' for name in sorted(MANIFEST_REQUIRED))}
    if mode == 'offline':
        add_network(files, NETWORK_STAGES)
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
        name = stage.split('/')[-1]
        prefix = stage[:-len(name)]
        samples = []
        for attempt in (1, 2):
            filename = f'{name}-attempt-{attempt:02d}.png'
            raw = f'fixture {stage} {attempt}'.encode()
            files[prefix+filename] = raw
            samples.append(dict(attempt=attempt, file=filename, status='READY', consecutive=attempt,
                                elapsed_seconds=attempt, evidence=dict(sha256=hashlib.sha256(raw).hexdigest(),
                                                                       width=2280, height=1080)))
        files[stage+'.png'] = raw
        files[stage+'-readiness.json'] = json.dumps(dict(stage=name, expected_pid=pid, status='PASS',
            timeout_seconds=120, interval_seconds=5, required_consecutive=2, samples=samples))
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
            self.assertEqual(row['source_manifest_entries'], len(MANIFEST_REQUIRED))
            self.assertEqual(row['network']['offline_snapshots'], 21 if mode == 'offline' else 0)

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
        self.assertEqual(delta['normal']['reference_archive_sha256'], old['normal']['archive_sha256'])
        self.assertFalse(delta['normal']['reference_archive_sha256_verified'])
        new['normal']['stages'].reverse()
        with self.assertRaisesRegex(ValueError, 'stage inventory'):
            compare_revisions(old, new)

    def test_build_and_mode_mismatch(self):
        n = self.archive(fixture('normal'), 'n')
        for field, value in [('source_commit.txt', 'c'*40), ('apk.sha256', 'c'*64+'  '+APK), ('network-mode.txt', 'normal'), ('main-source.sha256', 'different manifest')]:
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

    def test_external_archive_sha256_binding(self):
        n, o = self.archive(fixture('normal'), 'n'), self.archive(fixture('offline'), 'o')
        hashes = [sha256(n), sha256(o)]
        self.assertFalse(compare(n, o)['normal']['archive_sha256_verified'])
        self.assertTrue(compare(n, o, ['sha256:'+h for h in hashes])['offline']['archive_sha256_verified'])
        for wrong in ([hashes[1], hashes[0]], ['0'*64, hashes[1]], ['bad', hashes[1]], [hashes[0], None]):
            with self.subTest(wrong=wrong), self.assertRaises(ValueError):
                compare(n, o, wrong)
        files = fixture('normal'); files['launch-meminfo.txt'] += '\nmodified'
        with self.assertRaisesRegex(ValueError, 'Archive SHA-256 mismatch'):
            summarize(self.archive(files, 'n'), hashes[0])

    def test_readiness_chronology_inventory_and_evidence(self):
        key = 'launch-readiness.json'
        for field, value in [('elapsed_seconds', 3), ('elapsed_seconds', float('nan')),
                             ('elapsed_seconds', True), ('attempt', 2), ('file', '../wrong.png'),
                             ('status', 'UNKNOWN'), ('consecutive', 2), ('evidence', {})]:
            files = fixture('normal'); data = json.loads(files[key]); data['samples'][0][field] = value
            files[key] = json.dumps(data)
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                summarize(self.archive(files))
        for name, value in [('launch-attempt-01.png', b'changed'), ('launch.png', b'changed'),
                            ('launch-attempt-99.png', b'extra')]:
            files = fixture('normal'); files[name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                summarize(self.archive(files))

    def test_rejected_attempt_resets_streak_and_binds_modern_capture(self):
        files = fixture('normal'); key = 'launch-readiness.json'; data = json.loads(files[key])
        first, second = data['samples']
        first.update(pid='100', capture_sha256=first['evidence']['sha256'])
        reject = dict(attempt=2, file='launch-attempt-02.png', elapsed_seconds=2,
                      status='REJECT', reason='fixture invalid surface', pid='100',
                      capture_sha256=hashlib.sha256(b'black').hexdigest())
        files[reject['file']] = b'black'
        accepted = files['launch.png']
        for i in (3, 4):
            filename = f'launch-attempt-{i:02d}.png'
            files[filename] = accepted
            if i == 3:
                third = dict(second, attempt=i, file=filename, elapsed_seconds=i, consecutive=1,
                             pid='100', capture_sha256=second['evidence']['sha256'])
            else:
                fourth = dict(third, attempt=i, file=filename, elapsed_seconds=i, consecutive=2)
        data['samples'] = [first, reject, third, fourth]
        files[key] = json.dumps(data)
        self.assertEqual(summarize(self.archive(files))['stages'][0]['attempts'], 4)
        files['launch-attempt-02.png'] = b'changed rejected frame'
        with self.assertRaisesRegex(ValueError, 'capture PID or digest'):
            summarize(self.archive(files))
        files['launch-attempt-02.png'] = b'black'
        first['consecutive'] = 2
        files[key] = json.dumps(data)
        with self.assertRaisesRegex(ValueError, 'Invalid accepted attempt'):
            summarize(self.archive(files))

    def test_modern_capture_pid_and_digest_required_for_every_row(self):
        files = fixture('normal'); key = 'launch-readiness.json'; data = json.loads(files[key])
        for row in data['samples']:
            row.update(pid='100', capture_sha256=row['evidence']['sha256'])
        files[key] = json.dumps(data)
        self.assertTrue(summarize(self.archive(files))['stages'][0]['capture_pid_digests'])
        for field, wrong in [('pid','999'), ('capture_sha256','0'*64)]:
            row = data['samples'][0]; old = row[field]; row[field] = wrong
            files[key] = json.dumps(data)
            with self.subTest(field=field), self.assertRaises(ValueError):
                summarize(self.archive(files))
            row[field] = old

    def test_apk_binary_and_source_manifest_binding(self):
        raw = b'fixture APK bytes'
        expected = hashlib.sha256(raw).hexdigest()
        normal, offline = fixture('normal'), fixture('offline')
        for files in (normal, offline):
            files['apk.sha256'] = expected+'  '+APK
        pair = compare(self.archive(normal, 'n'), self.archive(offline, 'o'))
        files = {name: normal[name] for name in ('source_commit.txt', 'apk.sha256', 'main-source.sha256')}
        files[APK] = raw
        path = self.archive(files, 'apk')
        report = verify_apk_archive(path, pair, 'sha256:'+sha256(path))
        self.assertEqual(report['apk_sha256'], expected)
        self.assertEqual(report['apk_size_bytes'], len(raw))
        self.assertTrue(report['archive_sha256_verified'])
        self.assertFalse(verify_apk_archive(path, pair)['archive_sha256_verified'])
        with self.assertRaisesRegex(ValueError, 'APK archive SHA-256 mismatch'):
            verify_apk_archive(path, pair, '0'*64)
        for name, value in [(APK, b'substituted'), ('source_commit.txt', 'f'*40),
                            ('apk.sha256', 'f'*64+'  '+APK), ('main-source.sha256', 'other manifest')]:
            wrong = dict(files); wrong[name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                verify_apk_archive(self.archive(wrong, 'apk'), pair)
        with self.assertRaisesRegex(ValueError, 'Duplicate APK archive member'):
            wrong = dict(files); wrong['network-mode.txt'] = 'normal'
            verify_apk_archive(self.archive(wrong, 'apk', duplicate=True), pair)
        wrong = dict(files); del wrong[APK]
        with self.assertRaises(KeyError):
            verify_apk_archive(self.archive(wrong, 'apk'), pair)

    def test_offline_requires_complete_disconnected_inventory(self):
        for name, value in [('launch-airplane.txt', 'disabled'), ('cycle-02/resume-wifi.txt', '1'),
                            ('final-connectivity.txt', 'Active default network: 101'),
                            ('relaunch-connectivity.txt', 'Active default network: none\nActive default network: 12'),
                            ('cycle-03/return-connectivity.txt', 'no active receipt'),
                            ('cycle-01/return-wifi.txt', None), ('unrelated-airplane.txt', 'enabled')]:
            files = fixture('offline')
            if value is None:
                del files[name]
            else:
                files[name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                summarize(self.archive(files))
        files = fixture('normal'); files['launch-wifi.txt'] = '0'
        with self.assertRaisesRegex(ValueError, 'network receipt inventory'):
            summarize(self.archive(files))

    def test_system_back_network_boundaries(self):
        for mode in ('normal', 'offline'):
            files = fixture(mode)
            files['system-back/return-method.txt'] = 'KEYCODE_BACK'
            if mode == 'offline':
                add_network(files, BACK_NETWORK_STAGES)
            result = summarize(self.archive(files))['network']
            self.assertTrue(result['system_back_trial'])
            self.assertEqual(result['offline_snapshots'], 24 if mode == 'offline' else 0)
            files['system-back/return-method.txt'] = 'tap'
            with self.assertRaisesRegex(ValueError, 'system Back method'):
                summarize(self.archive(files))
        files = fixture('offline'); files['system-back/return-method.txt'] = 'KEYCODE_BACK'
        with self.assertRaisesRegex(ValueError, 'network receipt inventory'):
            summarize(self.archive(files))

    def add_navigation(self, files, modern=True, back=False):
        folders = [f'cycle-{i:02d}' for i in range(1, 4)]
        if back:
            folders.append('system-back')
            files['system-back/return-method.txt'] = 'KEYCODE_BACK'
            if files['network-mode.txt'] == 'offline':
                add_network(files, BACK_NETWORK_STAGES)
        for folder in folders:
            for name in ('settings', 'return'):
                stage = folder+'/'+name
                rows = []
                for i in (1, 2, 3):
                    file = f'{name}-attempt-{i:02d}.png'
                    raw = f'{stage} {i}'.encode()
                    files[folder+'/'+file] = raw
                    fraction = (.0 if i == 1 else .5) if name == 'settings' else (.5 if i == 1 else .0)
                    row = dict(file=file, elapsed_seconds=i, status='REJECT' if i == 1 else 'MATCH',
                               fraction=fraction, consecutive=i-1,
                               evidence=dict(sha256=hashlib.sha256(raw).hexdigest(), width=2280, height=1080))
                    if modern:
                        row.update(pid='100', capture_sha256=row['evidence']['sha256'])
                    rows.append(row)
                files[stage+'.png'] = raw
                files[stage+'-trace.json'] = json.dumps(dict(stage=name, status='PASS', expected_pid='100', samples=rows))
        return files

    def test_navigation_timings_and_legacy_coverage(self):
        for modern, back in ((False, False), (True, True)):
            n = self.add_navigation(fixture('normal'), modern, back)
            o = self.add_navigation(fixture('offline'), modern, back)
            pair = compare(self.archive(n,'n'), self.archive(o,'o'))
            for mode in ('normal','offline'):
                nav = pair[mode]['navigation']
                self.assertEqual(nav['coverage'], 'recorded_transition_receipts')
                self.assertEqual(len(nav['stages']), 8 if back else 6)
                self.assertTrue(all(r['attempts']==3 and r['first_stable_match_seconds']==2 and
                                    r['completion_seconds']==3 and r['capture_pid_digests']==modern for r in nav['stages']))
        self.assertEqual(summarize(self.archive(fixture('normal')))['navigation'], dict(coverage='absent', stages=[]))

    def test_navigation_rejects_receipt_and_capture_mutations(self):
        key = 'cycle-01/settings-trace.json'
        for field, value in [('file','../outside.png'), ('elapsed_seconds',46), ('elapsed_seconds',float('nan')),
                             ('elapsed_seconds',True), ('pid','999'), ('capture_sha256','0'*64),
                             ('fraction',.5), ('fraction',True), ('status','MATCH'), ('consecutive',2),
                             ('evidence',{}), ('reason','invented')]:
            files = self.add_navigation(fixture('normal'))
            t = json.loads(files[key]); t['samples'][0][field] = value; files[key] = json.dumps(t)
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                summarize(self.archive(files))
        for name,value in [(key,None), ('cycle-01/settings-attempt-01.png',b'tampered'),
                           ('cycle-01/settings-attempt-99.png',b'extra'), ('cycle-01/settings.png',b'tampered')]:
            files = self.add_navigation(fixture('normal'))
            if value is None: del files[name]
            else: files[name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                summarize(self.archive(files))
        files = self.add_navigation(fixture('normal'))
        for name in list(files):
            if name.endswith('-trace.json'): del files[name]
        with self.assertRaisesRegex(ValueError,'captures without traces'):
            summarize(self.archive(files))

    def test_navigation_failed_decode_resets_streak(self):
        files = self.add_navigation(fixture('normal'))
        key = 'cycle-01/settings-trace.json'; trace = json.loads(files[key]); rows = trace['samples']
        rejected = rows[0]
        rejected.pop('fraction'); rejected.pop('evidence'); rejected['reason'] = 'invalid surface'
        files[key] = json.dumps(trace)
        self.assertEqual(summarize(self.archive(files))['navigation']['stages'][0]['first_stable_match_seconds'],2)
        rejected['reason'] = ''
        files[key] = json.dumps(trace)
        with self.assertRaisesRegex(ValueError,'rejected navigation'):
            summarize(self.archive(files))

    def test_pair_requires_matching_protocol_and_coverage(self):
        n = self.add_navigation(fixture('normal'))
        for o,error in ((self.add_navigation(fixture('offline'),back=True),'system Back'),
                        (fixture('offline'),'navigation receipt coverage'),
                        (self.add_navigation(fixture('offline'),modern=False),'capture receipt protocols')):
            with self.subTest(error=error), self.assertRaisesRegex(ValueError,error):
                compare(self.archive(n,'n'),self.archive(o,'o'))
        n = self.add_navigation(fixture('normal'),back=True)
        o = self.add_navigation(fixture('offline'),back=True)
        old = compare(self.archive(fixture('normal'),'oldn'), self.archive(fixture('offline'),'oldo'))
        new = compare(self.archive(n,'n'),self.archive(o,'o'))
        delta = compare_revisions(old,new)
        self.assertFalse(delta['normal']['same_system_back_protocol'])
        self.assertTrue(delta['offline']['candidate_system_back_trial'])
        self.assertFalse(delta['offline']['reference_system_back_trial'])

    def test_ambiguous_json_receipts_rejected_at_any_depth(self):
        for key, original, duplicate in (
                ('launch-readiness.json', '"status": "PASS"', '"status": "FAIL", "status": "PASS"'),
                ('launch-readiness.json', '"width": 2280', '"width": 1, "width": 2280'),
                ('cycle-01/settings-trace.json', '"status": "PASS"', '"status": "FAIL", "status": "PASS"'),
                ('cycle-01/settings-trace.json', '"width": 2280', '"width": 1, "width": 2280')):
            files = self.add_navigation(fixture('normal'))
            self.assertIn(original, files[key])
            files[key] = files[key].replace(original, duplicate, 1)
            with self.subTest(key=key, original=original), self.assertRaisesRegex(ValueError, 'Duplicate JSON receipt key'):
                summarize(self.archive(files))

    def test_nonfinite_json_receipts_rejected_even_in_unused_fields(self):
        for key in ('launch-readiness.json', 'cycle-01/settings-trace.json'):
            for invalid in ('NaN', 'Infinity', '-Infinity', '1e999', '-1e999'):
                files = self.add_navigation(fixture('normal'))
                files[key] = files[key][:-1] + ', "extra": ' + invalid + '}'
                with self.subTest(key=key, invalid=invalid), self.assertRaisesRegex(ValueError, 'Nonfinite JSON receipt'):
                    summarize(self.archive(files))

    def test_oversized_numeric_receipts_rejected_without_overflow(self):
        for key, field in (('launch-readiness.json', 'elapsed_seconds'),
                           ('cycle-01/settings-trace.json', 'elapsed_seconds'),
                           ('cycle-01/settings-trace.json', 'fraction')):
            files = self.add_navigation(fixture('normal'))
            trace = json.loads(files[key]); trace['samples'][0][field] = 10**400
            files[key] = json.dumps(trace)
            with self.subTest(key=key, field=field), self.assertRaises(ValueError):
                summarize(self.archive(files))

    def test_manifest_structure_and_core_inventory(self):
        original = fixture('normal')['main-source.sha256']
        for altered in ('', original+'not a hash  bad.gd\n', original+original.splitlines()[0]+'\n',
                        original+'a'*64+'  ../outside\n', original+'a'*64+'  /absolute\n',
                        original+'a'*64+'  scripts/./file.gd\n',
                        '\n'.join(line for line in original.splitlines() if not line.endswith('project.godot'))):
            files = fixture('normal'); files['main-source.sha256'] = altered
            with self.subTest(altered=altered), self.assertRaises(ValueError):
                summarize(self.archive(files))

    def test_duplicate_or_missing_members(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            summarize(self.archive(fixture('normal'), duplicate=True))
        files = fixture('normal'); del files['launch-meminfo.txt']
        with self.assertRaises(KeyError):
            summarize(self.archive(files))


class RevisionProtocolTests(unittest.TestCase):
    def fixture(self, back=False, modern=True, present=True):
        stages=[dict(stage=s, readiness_seconds=10, attempts=2, pss_kib=100, rss_kib=200,swap_pss_kib=0,native_heap_alloc_kib=30,capture_pid_digests=modern) for s in STAGES]
        nav=[f'cycle-{i:02d}/{name}' for i in range(1,4) for name in ('settings','return')]
        if back: nav+=['system-back/settings','system-back/return']
        navigation=dict(coverage='recorded_transition_receipts' if present else 'absent', stages=[dict(stage=s,attempts=3,first_stable_match_seconds=2.125,completion_seconds=4.25,capture_pid_digests=modern) for s in nav] if present else [])
        row=dict(checkout='a'*40,apk_sha256='b'*64,archive_sha256='c'*64,archive_sha256_verified=True,network=dict(system_back_trial=back),stages=stages,navigation=navigation,resume_native_alloc_change_kib=1)
        return {'normal':deepcopy(row),'offline':deepcopy(row)}
    def test_signed_matched_navigation(self):
        a=self.fixture(back=True);b=deepcopy(a)
        b['normal']['navigation']['stages'][0].update(attempts=2,first_stable_match_seconds=1.5,completion_seconds=2.25)
        b['offline']['navigation']['stages'][0]['completion_seconds']=5.5
        out=compare_revisions(a,b)
        self.assertTrue(out['normal']['navigation']['comparable_protocol'])
        self.assertEqual(out['normal']['navigation']['stages'][0],dict(stage='cycle-01/settings',attempts=-1,first_stable_match_seconds=-.625,completion_seconds=-2.0))
        self.assertEqual(out['offline']['navigation']['stages'][0]['completion_seconds'],1.25)
        self.assertEqual(len(out['normal']['navigation']['stages']),8)
    def test_back_mismatch(self):
        out=compare_revisions(self.fixture(),self.fixture(back=True))['normal']
        self.assertFalse(out['same_system_back_protocol']);self.assertFalse(out['navigation']['comparable_protocol']);self.assertEqual(out['navigation']['stages'],[])
        self.assertIn('different_system_back_protocol',out['navigation']['exclusions'])
    def test_coverage_mismatch(self):
        out=compare_revisions(self.fixture(present=False),self.fixture())['normal']['navigation']
        self.assertIn('different_navigation_coverage',out['exclusions']);self.assertEqual(out['stages'],[])
    def test_both_absent(self):
        out=compare_revisions(self.fixture(present=False),self.fixture(present=False))['normal']['navigation']
        self.assertEqual(out['exclusions'],['navigation_receipts_absent']);self.assertFalse(out['comparable_protocol'])
    def test_capture_protocol_mismatch(self):
        out=compare_revisions(self.fixture(modern=False),self.fixture())['normal']
        self.assertFalse(out['same_readiness_capture_protocol']);self.assertIn('different_navigation_capture_protocol',out['navigation']['exclusions']);self.assertEqual(out['navigation']['stages'],[])
    def test_stage_inventory_mismatch(self):
        a=self.fixture();b=deepcopy(a);b['normal']['navigation']['stages'].reverse()
        out=compare_revisions(a,b)['normal']['navigation']
        self.assertIn('different_navigation_stage_inventory',out['exclusions']);self.assertFalse(out['comparable_protocol'])
    def test_same_legacy_protocol_is_explicit(self):
        out=compare_revisions(self.fixture(modern=False),self.fixture(modern=False))['normal']
        self.assertTrue(out['same_readiness_capture_protocol']);self.assertTrue(out['navigation']['comparable_protocol']);self.assertEqual(len(out['navigation']['stages']),6)
    def test_malformed_empty_recorded_coverage(self):
        a=self.fixture();b=deepcopy(a)
        for v in (a,b):v['normal']['navigation']['stages']=[]
        self.assertFalse(compare_revisions(a,b)['normal']['navigation']['comparable_protocol'])
    def test_identical_partial_navigation_inventory_is_not_comparable(self):
        for back in (False, True):
            a=self.fixture(back=back); b=deepcopy(a)
            for v in (a,b):
                v['normal']['navigation']['stages'].pop()
            out=compare_revisions(a,b)['normal']['navigation']
            self.assertIn('incomplete_navigation_stage_inventory',out['exclusions'])
            self.assertFalse(out['comparable_protocol'])
            self.assertEqual(out['stages'],[])

    def test_readiness_inventory_still_hard_fail(self):
        a=self.fixture();b=deepcopy(a);b['normal']['stages'].reverse()
        with self.assertRaisesRegex(ValueError,'stage inventory'):compare_revisions(a,b)


class BuildEvidenceTests(unittest.TestCase):
    setUp = DiagnosticsTests.setUp
    archive = DiagnosticsTests.archive
    def test_build_evidence_valid_pair(self):
        apk, build = self.build_pair()
        report = self.verify_pair(apk, build)
        self.assertEqual(report['apk_entries'], 3)
        self.assertEqual(report['source_manifest_entries'], len(MANIFEST_REQUIRED))
        self.assertEqual(set(report['reference_sha256']), {'battle-reference.json','pending-reference.json'})

    def build_pair(self, entries=None):
        from io import BytesIO
        stream = BytesIO()
        if entries is None:
            entries = ['AndroidManifest.xml','assets/project.binary','lib/x86_64/libgodot_android.so']
        with ZipFile(stream, 'w') as archive:
            for name in entries:
                archive.writestr(name, entries[name] if isinstance(entries, dict) else b'fixture')
        raw = stream.getvalue()
        digest = hashlib.sha256(raw).hexdigest()
        original = fixture('normal')
        apk = {k:original[k] for k in ('source_commit.txt','main-source.sha256')}
        apk.update({APK:raw,'apk.sha256':digest+'  '+APK})
        build = {k:apk[k] for k in ('source_commit.txt','main-source.sha256')}
        build.update({'apk.sha256':digest+'  build/'+APK,'entries.txt':'\n'.join(entries)+'\n'})
        for stem in ('battle-reference','pending-reference'):
            data = b'{"schema":1}'
            apk[stem+'.json'] = data
            apk[stem+'.sha256'] = hashlib.sha256(data).hexdigest()+'  '+stem+'.json'
        return apk, build

    def verify_pair(self, apk, build, digests=None, **kwargs):
        a,b = self.archive(apk,'buildapk'),self.archive(build,'buildev')
        return verify_build_evidence(a,b,*(digests if digests is not None else (sha256(a),sha256(b))), **kwargs)

    def test_build_outer_digest_required(self):
        apk,build=self.build_pair()
        for bad in ('0'*64,'bad'):
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                self.verify_pair(apk,build,(bad,bad))

    def test_build_cross_archive_mismatch(self):
        for field, value in [('source_commit.txt','c'*40),('main-source.sha256',fixture('normal')['main-source.sha256'].replace('a'*64,'c'*64,1)),('apk.sha256','0'*64+'  build/'+APK),('entries.txt','unexpected')]:
            apk,build=self.build_pair();build[field]=value
            with self.subTest(field=field),self.assertRaises(ValueError):self.verify_pair(apk,build)

    def test_build_reference_corruption_and_ambiguity(self):
        for stem in ('battle-reference','pending-reference'):
            for raw in (b'altered',b'{"schema":1,"schema":2}',b'[]',b'{"schema":NaN}'):
                apk,build=self.build_pair();apk[stem+'.json']=raw
                if raw!=b'altered':apk[stem+'.sha256']=hashlib.sha256(raw).hexdigest()+'  '+stem+'.json'
                with self.subTest(stem=stem,raw=raw),self.assertRaises(ValueError):self.verify_pair(apk,build)

    def test_build_apk_binary_substitution(self):
        apk,build=self.build_pair();apk[APK]=b'not the original APK'
        with self.assertRaisesRegex(ValueError,'binary SHA-256'):self.verify_pair(apk,build)

    def test_build_invalid_abi_or_missing_entry(self):
        entries=['AndroidManifest.xml','assets/project.binary','lib/x86_64/libgodot_android.so']
        for names in (entries+['lib/arm64-v8a/libgodot_android.so'],entries[1:],entries[:-1]):
            apk,build=self.build_pair(names)
            with self.subTest(names=names),self.assertRaises(ValueError):self.verify_pair(apk,build)

    def test_build_duplicate_and_missing_receipts(self):
        apk,build=self.build_pair()
        apk['network-mode.txt']='normal'
        a,b=self.archive(apk,'dup',duplicate=True),self.archive(build,'buildev')
        with self.assertRaisesRegex(ValueError,'Duplicate build archive'):verify_build_evidence(a,b,sha256(a),sha256(b))
        del apk['pending-reference.sha256']
        with self.assertRaises(KeyError):self.verify_pair(apk,build)


    def native_pair(self):
        from android_lifecycle_diagnostics import NATIVE_BUILD_RECEIPTS
        apk, build = self.build_pair()
        for name, markers in NATIVE_BUILD_RECEIPTS.items():
            build[name] = 'Godot Engine v4.3.stable.official.77dcf97d8\n'+'\n'.join(markers)+'\n'
        build['badging.txt'] = (f"package: name='{PACKAGE}' versionCode='1'\n"
                                "native-code: 'x86_64'\ntargetSdkVersion:'34'\n")
        for stem, state in (('battle-reference','after_first'),('pending-reference','baseline')):
            data = json.dumps(dict(schema=1, canvas=[1520,720], physical=[2280,1080],
                                   **{state: {'version':1,'faction':0}})).encode()
            apk[stem+'.json'] = data
            apk[stem+'.sha256'] = hashlib.sha256(data).hexdigest()+'  '+stem+'.json'
        return apk, build

    def test_expected_checkout(self):
        apk, build = self.build_pair()
        self.assertFalse(self.verify_pair(apk, build)['checkout_verified'])
        self.assertTrue(self.verify_pair(apk, build, expected_checkout='a'*40)['checkout_verified'])
        for bad in ('b'*40, 'a'*7, 'A'*40, ''):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.verify_pair(apk, build, expected_checkout=bad)

    def test_native_receipts_opt_in(self):
        apk, build = self.native_pair()
        self.assertEqual(self.verify_pair(apk, build)['native_receipts']['coverage'], 'not_requested')
        result = self.verify_pair(apk, build, require_native_receipts=True)['native_receipts']
        self.assertEqual(result['coverage'], 'archived_native_receipts')
        self.assertEqual(result['package'], PACKAGE)
        self.assertTrue(result['shared_first_turn_state'])
        self.assertEqual(sum(result['logs'].values()), 14)

    def test_native_receipts_missing_duplicate_and_error(self):
        key = 'pending-reference.log'
        marker = 'PASS native Back legal order: single cancel, selection preserved, all save bytes unchanged'
        for transform in (lambda t:t.replace(marker,''), lambda t:t+'\n'+marker+'\n',
                          lambda t:t+'\nSCRIPT ERROR: broken\n', lambda t:t.replace('4.3.stable','4.4.stable')):
            apk, build = self.native_pair();build[key]=transform(build[key])
            with self.assertRaises(ValueError): self.verify_pair(apk, build, require_native_receipts=True)
        apk, build = self.native_pair();del build[key]
        with self.assertRaises(KeyError): self.verify_pair(apk, build, require_native_receipts=True)

    def test_native_receipts_badging_mismatch(self):
        for old, new in ((PACKAGE,'other.package'),('x86_64','arm64-v8a'),("'34'","'33'")):
            apk, build = self.native_pair();build['badging.txt']=build['badging.txt'].replace(old,new)
            with self.subTest(old=old),self.assertRaises(ValueError): self.verify_pair(apk, build, require_native_receipts=True)

    def test_native_reference_geometry_and_shared_state(self):
        for key,value in (('schema',True),('physical',[1080,2280]),('baseline',{}),('baseline',{'version':2,'faction':0})):
            apk, build = self.native_pair();name='pending-reference.json'
            ref=json.loads(apk[name]);ref[key]=value;apk[name]=json.dumps(ref).encode()
            apk['pending-reference.sha256']=hashlib.sha256(apk[name]).hexdigest()+'  '+name
            with self.subTest(key=key,value=value),self.assertRaises(ValueError): self.verify_pair(apk, build, require_native_receipts=True)


    def remap_pair(self, mutate=None):
        from android_lifecycle_diagnostics import PROTECTED_INFANTRY_PRELOADS
        entries = {'AndroidManifest.xml':b'fixture','assets/project.binary':b'fixture',
                   'lib/x86_64/libgodot_android.so':b'fixture'}
        for stem in PROTECTED_INFANTRY_PRELOADS:
            path = 'scripts/ui/'+stem
            entries['assets/'+path+'.gd.remap'] = ('[remap]\n\npath="res://'+path+'.gdc"\n').encode()
            entries['assets/'+path+'.gdc'] = b'compiled'
        scene = '.godot/exported/123/export-'+'a'*32+'-Main.scn'
        entries['assets/scenes/Main.tscn.remap'] = ('[remap]\n\npath="res://'+scene+'"\n').encode()
        entries['assets/'+scene] = b'compiled'
        if mutate:
            mutate(entries)
        return self.build_pair(entries)

    def test_remap_inventory_opt_in(self):
        apk, build = self.remap_pair()
        self.assertEqual(self.verify_pair(apk,build)['compiled_resources']['coverage'],'not_requested')
        result = self.verify_pair(apk,build,require_remaps=True)['compiled_resources']
        self.assertEqual((result['scripts'], result['scenes'], result['protected_preloads']), (7,1,7))

    def test_remap_missing_empty_and_orphan_targets(self):
        key = 'assets/scripts/ui/MedicStudioKitReview.gdc'
        for mutation in (lambda e:e.pop(key), lambda e:e.update({key:b''}),
                         lambda e:e.update({'assets/scripts/ui/Orphan.gdc':b'compiled'}),
                         lambda e:e.update({'assets/.godot/exported/123/orphan.scn':b'compiled'})):
            apk,build=self.remap_pair(mutation)
            with self.assertRaises(ValueError): self.verify_pair(apk,build,require_remaps=True)

    def test_remap_redirect_and_malformed_text(self):
        key = 'assets/scripts/ui/MedicStudioKitReview.gd.remap'
        for data in (b'[remap]\n\npath="res://scripts/ui/MedicStudioSculptReview.gdc"\n',
                     b'[remap]\n\npath="res://../bad.gdc"\n', b'garbage', b'\xff', b'x'*4097):
            apk,build=self.remap_pair(lambda e:e.update({key:data}))
            with self.subTest(data=data[:40]),self.assertRaises(ValueError):self.verify_pair(apk,build,require_remaps=True)

    def test_remap_protected_dependency_and_main(self):
        for prefix in ('assets/scripts/ui/SniperStudioSculptReview','assets/scenes/Main'):
            def mutation(entries):
                for name in list(entries):
                    if name.startswith(prefix) or (prefix.endswith('/Main') and name.endswith('-Main.scn')):
                        del entries[name]
            apk,build=self.remap_pair(mutation)
            with self.assertRaises(ValueError):self.verify_pair(apk,build,require_remaps=True)

    def test_remap_scene_name_and_duplicate_target(self):
        for extra in ('assets/scenes/Other.tscn.remap','assets/other/Main.tscn.remap'):
            apk,build=self.remap_pair(lambda e:e.update({extra:e['assets/scenes/Main.tscn.remap']}))
            with self.assertRaises(ValueError):self.verify_pair(apk,build,require_remaps=True)

    def test_remap_unsafe_paths(self):
        for name in ('assets/scripts/../ui/alias.gdc','assets/scripts//ui/alias.gdc','assets/scripts\\ui/alias.gdc'):
            apk,build=self.remap_pair(lambda e:e.update({name:b'compiled'}))
            with self.assertRaisesRegex(ValueError,'Unsafe exported resource path'):
                self.verify_pair(apk,build,require_remaps=True)


if __name__ == '__main__':
    unittest.main(verbosity=2)
