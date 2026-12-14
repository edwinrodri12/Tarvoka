import json
import tempfile
import unittest
from pathlib import Path

from PIL import Image
from check_android_menu_identity import TEMPLATES, unpack_mask
from check_android_menu_tap import receipt as action_receipt, touch
from audit_android_lifecycle_artifacts import APK, PACKAGE, audit, delta, digest, frame, audit_boundary, audit_background, trace
from check_android_playable_frames import QA_VIEWPORT, check_frames

CHECKOUT = 'a' * 40


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(str(value) + '\n', encoding='utf-8')


def fixture(root, settings_layout='legacy'):
    dirs = [root / n for n in ('apk', 'build', 'normal', 'offline')]
    for d in dirs:
        d.mkdir()
        write(d / 'source_commit.txt', CHECKOUT)
    (dirs[0] / APK).write_bytes(b'fake APK fixture')
    sha = digest(dirs[0] / APK)
    for d in dirs:
        write(d / 'apk.sha256', sha + '  ' + ('build/' if d == dirs[1] else '') + APK)
    images = []
    for offset in (0, 100):
        im = Image.new('RGB', (80, 45))
        im.putdata([((x*19+y*13+offset)%256, (x*3+y*29+offset)%256, (x*31+y*7+offset)%256) for y in range(45) for x in range(80)])
        p = root / f'img-{offset}.png'
        im = im.resize((2280, 1080), Image.Resampling.NEAREST)
        target = 'home' if offset == 0 else ('settings_audio_v1' if settings_layout == 'audio-v1' else 'settings')
        for _, box, color, size, encoded in TEMPLATES[target]:
            im.paste((10,20,32),box)
            mask = Image.new('L',size)
            for xy in unpack_mask(encoded,size):
                mask.putpixel(xy,255)
            mask = mask.resize((box[2]-box[0],box[3]-box[1]),Image.Resampling.NEAREST)
            im.paste((235,235,235) if color == 'white' else (240,195,40),box,mask)
        im.save(p)
        images.append((p.read_bytes(), *frame(p)))
    home, settings = images
    fraction = delta(home[2], settings[2])
    def stage(d, s, pid, image, nav=False):
        d.mkdir(parents=True, exist_ok=True)
        rows = []
        for i in range(1, 4 if nav else 3):
            name = f'{s}-attempt-{i:02d}.png'
            rejected = nav and i == 1
            selected = (home if s == 'settings' else settings) if rejected else image
            (d / name).write_bytes(selected[0])
            row = dict(file=name, elapsed_seconds=i, pid=pid, capture_sha256=selected[1],
                       status='REJECT' if rejected else ('MATCH' if nav else 'READY'),
                       consecutive=i-1 if nav else i, evidence={'sha256':selected[1]})
            if nav:
                row['fraction'] = round(delta(home[2], selected[2]), 4)
            else:
                row['attempt'] = i
            rows.append(row)
        (d / (s + '.png')).write_bytes(image[0])
        write(d / (s + ('-trace.json' if nav else '-readiness.json')), json.dumps(dict(stage=s, status='PASS', expected_pid=pid, samples=rows)))
    def write_boundary(d, s, ready=False, runtime=True):
        for name in (s, s+'-ready') if ready else (s,):
            write(d / (name+'-activities.txt'), 'topResumedActivity: '+PACKAGE+'/.Main')
            write(d / (name+'-displays.txt'), 'mCurrentFocus=Window{1 '+PACKAGE+'/.Main}')
            if ready:
                write(d / (name+'-windows.txt'), 'Window{1 '+PACKAGE+'/.Main}')
        if runtime:
            write(d / (s+'-process-logcat.txt'), '')
    def write_taps(directory, system_back=False):
        for target, image in (('home',home),('settings',settings)):
            prefix = 'pre-tap-' + target
            (directory/(prefix+'.png')).write_bytes(image[0])
            for boundary in ('before','after'):
                write(directory/(prefix+'-'+boundary+'-pid.txt'),'100')
                write(directory/(prefix+'-'+boundary+'-activities.txt'),'topResumedActivity: '+PACKAGE+'/.Main')
                write(directory/(prefix+'-'+boundary+'-displays.txt'),'mCurrentFocus=Window{1 '+PACKAGE+'/.Main}')
            write(directory/(prefix+'.json'),json.dumps(action_receipt(directory,target,'100',system_back and target=='settings',settings_layout=settings_layout)))
    def network(d, s):
        for suffix, v in [('airplane', 'enabled'), ('wifi', '0'), ('connectivity', 'Active default network: none')]:
            write(d / f'{s}-{suffix}.txt', v)
    for d in dirs[2:]:
        if settings_layout != 'legacy':
            write(d/'settings-layout.txt', settings_layout)
        for name, value in [('network-mode', d.name), ('requested-cycles', '3'), ('device-qemu', '1'), ('device-abis','x86_64,x86'), ('device-sdk','33'), ('install','Success'), ('initial-packages',''), ('immersive-confirmation','confirmed'), ('launcher',PACKAGE+'/.Main'), ('launch-pid','100'), ('relaunch-pid','200'), ('events',''), ('resume-last-cycle','cycle-03/resume.png')]:
            write(d / (name + '.txt'), value)
        stage(d, 'launch', '100', home)
        stage(d, 'relaunch', '200', home)
        write_boundary(d, 'launch', ready=True)
        write_boundary(d, 'relaunch', ready=True)
        write_boundary(d, 'final')
        write(d/'final-pid.txt', '200')
        write(d/'stopped-pid-status.txt', '1')
        (d/'stopped-pid.txt').write_bytes(b'')
        (d/'stopped-pid-stderr.txt').write_bytes(b'')
        for name in ('pre-stop-process-logcat.txt', 'final-logcat.txt', 'final-events.txt'):
            write(d/name, '')
        (d / 'resume.png').write_bytes(home[0])
        write(d / 'frame-receipt.json', json.dumps(check_frames(d, QA_VIEWPORT)))
        if d.name == 'offline':
            for s in ('before-launch','launch','launch-after','relaunch','relaunch-after','final'):
                network(d,s)
        for i in range(1,4):
            c = d / f'cycle-{i:02d}'
            stage(c,'resume','100',home)
            stage(c,'settings','100',settings,True)
            stage(c,'return','100',home,True)
            write_boundary(c, 'resume', ready=True)
            write_boundary(c, 'navigation')
            for s in ('resume','navigation'):
                write(c / (s+'-pid.txt'), '100')
            for name in ('background-resumed.txt','background-activities.txt'):
                write(c / name,'topResumedActivity: launcher/.Home')
            write(c / 'background-pid.txt','100')
            write_taps(c)
            if d.name == 'offline':
                for s in ('resume','resume-after','before-navigation','settings','return'):
                    network(c,s)
        back = d / 'system-back'
        back.mkdir()
        (back / 'resume.png').write_bytes(home[0])
        stage(back,'settings','100',settings,True)
        stage(back,'return','100',home,True)
        write(back / 'return-method.txt','KEYCODE_BACK')
        for s in ('before','settings','navigation'):
            write(back / (s+'-pid.txt'),'100')
            write_boundary(back, s, runtime=s=='navigation')
        write_taps(back, system_back=True)
        if d.name == 'offline':
            for s in ('before-navigation','settings','return'):
                network(back,s)
    return dirs


class AuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.dirs = fixture(Path(cls.tmp.name))

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_valid(self):
        out = audit(CHECKOUT, *self.dirs)
        self.assertEqual(out['offline']['offline_snapshots'], 24)
        self.assertEqual(out['normal']['system_back']['pid'], '100')
        self.assertEqual(out['normal']['system_back']['return_delta'], 0)
        self.assertEqual(len(out['normal']['cycles']), 3)
        self.assertEqual(len(out['normal']['touches']), 6)
        self.assertEqual(len(out['offline']['touches']), 6)

    def test_api36_archive_needs_explicit_sdk(self):
        with tempfile.TemporaryDirectory() as tmp:
            dirs=fixture(Path(tmp),'audio-v1')
            for d in dirs[2:]:
                write(d/'device-sdk.txt','36')
            out=audit(CHECKOUT,*dirs,settings_layout='audio-v1',expected_sdk='36')
            self.assertEqual(out['status'],'PASS')
            with self.assertRaisesRegex(ValueError,'Not expected emulator'):
                audit(CHECKOUT,*dirs,settings_layout='audio-v1')
            with self.assertRaisesRegex(ValueError,'Invalid QA SDK profile'):
                audit(CHECKOUT,*dirs,settings_layout='audio-v1',expected_sdk='34')

    def test_full_audio_profile_receipts_and_cross_profile_denial(self):
        with tempfile.TemporaryDirectory() as tmp:
            dirs = fixture(Path(tmp), 'audio-v1')
            out = audit(CHECKOUT, *dirs, settings_layout='audio-v1')
            for mode in ('normal','offline'):
                self.assertEqual(len(out[mode]['touches']), 6)
                self.assertEqual(out[mode]['system_back']['actions']['settings']['settings_layout'], 'audio-v1')
            with self.assertRaisesRegex(ValueError, 'Settings layout receipt mismatch'):
                audit(CHECKOUT, *dirs)
            marker = dirs[2]/'settings-layout.txt'
            marker.unlink()
            with self.assertRaisesRegex(ValueError, 'Settings layout receipt mismatch'):
                audit(CHECKOUT, *dirs, settings_layout='audio-v1')
            write(marker, 'audio-v1')
            receipt = dirs[2]/'cycle-01/pre-tap-settings.json'
            row = json.loads(receipt.read_text())
            row.pop('settings_layout')
            write(receipt, json.dumps(row))
            with self.assertRaisesRegex(ValueError, 'Pre-touch receipt mismatch'):
                audit(CHECKOUT, *dirs, settings_layout='audio-v1')

    def check_mutation(self, path, data):
        old = path.read_bytes() if path.exists() else None
        try:
            if data is None:
                path.unlink()
            else:
                path.write_bytes(data)
            with self.assertRaises((ValueError, OSError)):
                audit(CHECKOUT, *self.dirs)
        finally:
            if old is None:
                path.unlink(missing_ok=True)
            else:
                path.write_bytes(old)

    def test_background_receipts_require_real_foreign_activity_and_original_pid(self):
        _, _, n, _ = self.dirs
        cycle = n/'cycle-01'
        paths = [cycle/name for name in ('background-activities.txt','background-resumed.txt','background-pid.txt')]
        original = [p.read_bytes() for p in paths]
        cases = [(b'', b'', b'100'), (b'topResumedActivity: launcher/.Home', b'', b'100'),
                 (b'topResumedActivity: null', b'topResumedActivity: null', b'100'),
                 (b'topResumedActivity: '+PACKAGE.encode()+b'/.Main',)*2+(b'100',),
                 (original[0], original[1], b'999'),
                 (b'topResumedActivity: launcher/.Home\nResumedActivity: other/.Home',)*2+(b'100',)]
        try:
            for values in cases:
                with self.subTest(values=values):
                    for path, value in zip(paths, values):
                        path.write_bytes(value)
                    with self.assertRaises(ValueError):
                        audit_background(cycle, '100')
        finally:
            for path, value in zip(paths, original):
                path.write_bytes(value)
        audit_background(cycle, '100')

    def test_independent_audit_rejects_missing_or_tampered_cycle_action(self):
        _, _, n, _ = self.dirs
        self.check_mutation(n/'cycle-01/pre-tap-home.json', None)
        self.check_mutation(n/'cycle-02/pre-tap-settings-after-pid.txt', b'999')

    def test_action_component_continuity_even_with_valid_pid(self):
        _, _, n, _ = self.dirs
        cycle = n/'cycle-01'
        paths = [cycle/f'pre-tap-home-{boundary}-{kind}.txt'
                 for boundary in ('before','after') for kind in ('activities','displays')]
        original = [path.read_bytes() for path in paths]
        action = cycle/'pre-tap-home.json'
        original_action = action.read_bytes()
        try:
            for path, value in zip(paths[2:], original[2:]):
                path.write_bytes(value.replace(b'/.Main', b'/.Other'))
            with self.assertRaisesRegex(ValueError, 'Activity changed before menu action'):
                action_receipt(cycle, 'home', '100')
            for path, value in zip(paths[:2], original[:2]):
                path.write_bytes(value.replace(b'/.Main', b'/.Other'))
            action.write_text(json.dumps(action_receipt(cycle, 'home', '100')))
            with self.assertRaisesRegex(ValueError, 'Activity changed before menu action'):
                audit(CHECKOUT, *self.dirs)
        finally:
            for path, value in zip(paths, original):
                path.write_bytes(value)
            action.write_bytes(original_action)

    def test_final_live_pid_guard_and_stale_receipt(self):
        _, _, n, _ = self.dirs
        image = (n/'launch.png').read_bytes()
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            for fault in ('none','last-pid','physical'):
                calls = []
                def run(*args):
                    calls.append(args)
                    if args[:2] == ('shell','getprop'):
                        return {'ro.kernel.qemu': b'0' if fault == 'physical' else b'1',
                                'ro.boot.qemu': b'0', 'ro.product.cpu.abilist': b'x86_64',
                                'ro.build.version.sdk': b'33'}[args[2]]
                    if args[:2] == ('shell','pidof'):
                        count = sum(c[:2] == ('shell','pidof') for c in calls)
                        return b'999' if fault == 'last-pid' and count == 3 else b'100'
                    if args[:3] == ('shell','dumpsys','activity'):
                        return ('topResumedActivity: '+PACKAGE+'/.Main').encode()
                    if args[:3] == ('shell','dumpsys','window'):
                        return ('mCurrentFocus=Window{1 '+PACKAGE+'/.Main}').encode()
                    if args == ('exec-out','screencap','-p'):
                        return image
                    if args[:3] == ('shell','input','tap'):
                        return b''
                    raise AssertionError(args)
                receipt_path = directory/'pre-tap-home.json'
                if fault == 'none':
                    touch(directory, 'home', '100', run)
                    self.assertTrue(receipt_path.exists())
                    self.assertEqual(calls[-2], ('shell','pidof',PACKAGE))
                    self.assertEqual(calls[-1], ('shell','input','tap','456','750'))
                else:
                    receipt_path.write_text('previous result')
                    with self.assertRaises(ValueError):
                        touch(directory, 'home', '100', run)
                    self.assertFalse(receipt_path.exists())
                    self.assertFalse(any(c[:2] == ('shell','input') for c in calls))

    def test_initial_install_evidence_required(self):
        _, _, n, _ = self.dirs
        self.check_mutation(n/'initial-packages.txt', ('package:'+PACKAGE).encode())
        self.check_mutation(n/'immersive-confirmation.txt', b'null')

    def test_archived_boundaries_reject_runtime_and_focus_failures(self):
        _, _, n, o = self.dirs
        cases = [(n, 'launch', True, 'launch-ready-activities.txt', b'topResumedActivity: launcher/.Home'),
                 (n, 'launch', True, 'launch-ready-windows.txt', b'Window{2 ImmersiveModeConfirmation}'),
                 (o/'cycle-01', 'resume', True, 'resume-ready-displays.txt', b'mCurrentFocus=null'),
                 (o/'cycle-02', 'navigation', False, 'navigation-process-logcat.txt', b'SCRIPT ERROR: fixture'),
                 (n/'system-back', 'navigation', False, 'navigation-process-logcat.txt', b'FATAL EXCEPTION: fixture'),
                 (o, 'relaunch', True, 'relaunch-process-logcat.txt', None)]
        for directory, stage, ready, name, data in cases:
            with self.subTest(name=name):
                path = directory / name
                original = path.read_bytes()
                try:
                    if data is None:
                        path.unlink()
                    else:
                        path.write_bytes(data)
                    with self.assertRaises((ValueError, OSError)):
                        audit_boundary(directory, stage, ready=ready)
                finally:
                    path.write_bytes(original)

    def test_first_accepted_settings_frame_requires_semantic_identity(self):
        _, _, n, _ = self.dirs
        cycle = n/'cycle-01'
        path = cycle/'settings-attempt-02.png'
        trace_path = cycle/'settings-trace.json'
        original, original_trace = path.read_bytes(), trace_path.read_bytes()
        try:
            with Image.open(path) as source:
                wrong = source.convert('RGB')
            for _, box, _, _, _ in TEMPLATES['settings']:
                wrong.paste((10,20,32), box)
            wrong.save(path)
            sha, sample = frame(path)
            _, home = frame(n/'launch.png')
            fraction = delta(home, sample)
            self.assertGreaterEqual(fraction, .20)
            data = json.loads(original_trace)
            data['samples'][1].update(capture_sha256=sha, evidence={'sha256':sha}, fraction=round(fraction,4))
            trace_path.write_text(json.dumps(data))
            with self.assertRaisesRegex(ValueError, 'Unexpected settings header'):
                trace(cycle, 'settings', '100', home)
        finally:
            path.write_bytes(original)
            trace_path.write_bytes(original_trace)

    def test_root_frame_receipt_recomputed(self):
        _, _, n, _ = self.dirs
        path = n/'frame-receipt.json'
        data = json.loads(path.read_text())
        data['frames']['launch']['width'] = 960
        self.check_mutation(path, json.dumps(data).encode())

    def test_terminal_boundary_rejects_late_failure(self):
        _, _, n, _ = self.dirs
        for name, value in [('final-events.txt', f'am_anr {PACKAGE}'.encode()),
                            ('final-process-logcat.txt', b'SCRIPT ERROR: late'),
                            ('pre-stop-process-logcat.txt', b'Parse Error: late'),
                            ('final-pid.txt', b'999'), ('stopped-pid-status.txt', b'2'),
                            ('stopped-pid.txt', b'100'), ('stopped-pid-stderr.txt', b'error: device offline'),
                            ('final-logcat.txt', None),
                            ('final-displays.txt', b'mCurrentFocus=null')]:
            with self.subTest(name=name):
                self.check_mutation(n/name, value)

    def test_reject_mutations(self):
        a,b,n,o = self.dirs
        for path, data in [(a/APK,b'tampered'), (b/'source_commit.txt',b'b'*40), (n/'apk.sha256',b'bad'),
                           (o/'cycle-02/settings-wifi.txt',b'1'), (o/'final-airplane.txt',None),
                           (o/'launch-connectivity.txt',b'Active default network: none\nActive default network: 100'),
                           (n/'launch-wifi.txt',b'0'), (n/'cycle-02/navigation-pid.txt',b'999'),
                           (o/'cycle-03/resume.png',b'not a PNG'), (n/'resume.png',b'tampered'),
                           (o/'events.txt',f'am_anr {PACKAGE}'.encode()),
                           (n/'system-back/return-method.txt',b'TAP'), (o/'system-back/navigation-pid.txt',b'200'),
                           (o/'system-back/settings-wifi.txt',b'1'), (n/'system-back/settings-displays.txt',b'mCurrentFocus=null'),
                           (n/'system-back/pre-tap-settings.json',b'{}'),
                           (o/'system-back/pre-tap-settings-after-pid.txt',b'999'),
                           (n/'cycle-01/background-resumed.txt',f'{PACKAGE}/.Main'.encode()),
                           (n/'cycle-01/settings-trace.json',b'{}'),
                           (n/'system-back/settings-attempt-01.png',b'tampered rejected PNG')]:
            with self.subTest(path=path.name):
                if path.name == 'settings-trace.json':
                    old = path.read_bytes()
                    try:
                        path.write_bytes(data)
                        with self.assertRaises(KeyError):
                            audit(CHECKOUT,*self.dirs)
                    finally:
                        path.write_bytes(old)
                else:
                    self.check_mutation(path,data)


if __name__ == '__main__':
    unittest.main()
