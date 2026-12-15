"""Collect/replay active battle calibration on the exact admitted x86 APK.

Do not use this script as a release gate. Require measured command geometry
AND provisional template matching, with visual review still outstanding.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import tempfile
import time
import zipfile

import active_lifecycle_contract as contract
import android_3d_metrics as metrics
import active_command_guard as command
import command_geometry as measured_command
import admit_3d_api36_runtime as admission
import collect_android_3d_calibration as pending
from audit_3d_runtime_calibration import capture as audit_capture

BEFORE = {'home': 'home', 'home_relaunch': 'home', 'save': 'command', 'resume': 'command',
          'end_initial': 'hud', 'menu_after_first': 'hud', 'end_after_first': 'hud', 'end_relaunch': 'hud'}
AFTER = {name: 'command' if name in ('menu_after_first', 'save') else 'hud' for name in contract.ACTIONS}
CONTROLS = {'end_initial': 'end_turn_button', 'end_after_first': 'end_turn_button',
            'end_relaunch': 'end_turn_button', 'menu_after_first': 'menu_button'}
SLOTS = {'auto': pending.AUTO, 'manual': pending.MANUAL}
need = admission.need


class ActiveDevice(pending.Device):
    def __init__(self, out, apk, legacy, guard, ref):
        super().__init__(out, apk, legacy)
        self.guard = guard
        self.ref = ref
        self.records = {}

    def sample(self, name, stage, pid, action, surface, *, dispatch=False):
        if surface == 'home':
            raw, row, focus = self.menu.await_stable(pid, self.component, 'home', timeout=120)
            hit = self.menu.geometry(row, focus['windows'])['continue']
            need(not hit['disabled'] and pending.point_in(action['physical'], hit['hit']), 'Entry misses actual Continue')
        elif surface == 'hud':
            raw, row, focus, _ = self.stable_hud(pid, False, action, CONTROLS.get(name), check_point=dispatch)
        else:
            focus = self.focus(pid)
            raw = self.log(pid)
            row = measured_command.latest(raw, pid)
        bars = self.nav.check(focus['windows'], action)
        if surface == 'command':
            measured_command.checked(row, bars, action['physical'] if dispatch else None,
                                     name if dispatch else None)
        pending.write_json(self.out / ('focus-' + name + '-' + stage + '-layout.json'), focus)
        (self.out / (name + '-' + stage + '-layout.log')).write_text(raw + '\n')
        digest = self.capture(name, stage, pid, action, bars)
        final = self.focus(pid, name + '-' + stage + '-verified')
        need(self.nav.check(final['windows'], action) == bars, 'Navigation changed after capture')
        current = self.log(pid)
        (self.out / (name + '-' + stage + '-verified.log')).write_text(current + '\n')
        if surface == 'home':
            need(self.menu.latest(current, pid) == row, 'Home layout changed after capture')
        elif surface == 'hud':
            need(self.phase.latest(current, pid) == row, 'HUD layout changed after capture')
        elif surface == 'command':
            need(measured_command.latest(current, pid) == row, 'Command layout changed after capture')
        proof = self.guard.verify(self.out / (name + '-' + stage + '.png')) if surface == 'command' else None
        return dict(surface=surface, sha256=digest, bars=bars, command_match=proof,
                    command_geometry=row if surface == 'command' else None,
                    layout_sha256=admission.file_sha(self.out / (name + '-' + stage + '-layout.log')),
                    verified_sha256=admission.file_sha(self.out / (name + '-' + stage + '-verified.log')))

    def action(self, name, pid, point):
        need(len(self.actions) < len(contract.ACTIONS) and contract.ACTIONS[len(self.actions)] == name, 'Unexpected active action')
        action = self.back.action_record(name, point, pid, False)
        before = self.sample(name, 'before', pid, action, BEFORE[name], dispatch=True)
        # For command inputs, both the previous and a fresh captured screen
        # must match. Never use legacy 2D coordinates or pixel predicates.
        if BEFORE[name] == 'command':
            second = self.sample(name, 'confirm', pid, action, 'command', dispatch=True)
            need(second['bars'] == before['bars'] and second['command_geometry'] == before['command_geometry'],
                 'Command geometry changed')
        else:
            second = None
        dispatch = self.focus(pid, name + '-dispatch')
        need(self.nav.check(dispatch['windows'], action) == before['bars'], 'Navigation changed before dispatch')
        # Recheck the most recent measured geometry immediately before input.
        current = self.log(pid)
        previous = (self.out / (name + '-before-verified.log')).read_text()
        if BEFORE[name] == 'home':
            need(self.menu.latest(current, pid) == self.menu.latest(previous, pid), 'Home geometry changed at dispatch')
        elif BEFORE[name] == 'hud':
            need(self.phase.latest(current, pid) == self.phase.latest(previous, pid), 'HUD geometry changed at dispatch')
        elif BEFORE[name] == 'command':
            receipt = measured_command.latest(current, pid)
            need(receipt == before['command_geometry'], 'Command geometry changed at dispatch')
            measured_command.checked(receipt, before['bars'], action['physical'], name)
        command_count = measured_command.count(current, pid) if name == 'menu_after_first' else 0
        (self.out / (name + '-dispatch.log')).write_text(current + '\n')
        begin_ns = time.monotonic_ns()
        self.back.dispatch(action, self.qa.adb, self.qa.pid)
        time.sleep(2)
        after = self.sample(name, 'after', pid, action, AFTER[name])
        need(after['bars'] == before['bars'], 'Navigation changed across active action')
        if name == 'menu_after_first':
            need(after['command_geometry']['count'] > command_count, 'No fresh command receipt after opening')
        if name in ('menu_after_first', 'resume'):
            need(before['sha256'] != after['sha256'], 'No captured navigation change')
        result = dict(action=action, before=before, confirm=second, after=after,
                      dispatch_sha256=admission.file_sha(self.out / (name + '-dispatch.log')))
        pending.write_json(self.out / (name + '-active-action.json'), result)
        self.records[name] = admission.file_sha(self.out / (name + '-active-action.json'))
        self.actions.append(name)
        self.record_metrics(name,pid,begin_ns)

    def wait_save(self, slot, name, state):
        return self.qa.wait_save(SLOTS[slot], state, self.out, 'state-' + name)

    def checkpoint(self, slot, name):
        raw = self.qa.snapshot(SLOTS[slot])
        (self.out / ('checkpoint-' + name + '.json')).write_bytes(raw)
        return raw

    def manual_absent(self, phase):
        listing = self.qa.string('shell', 'run-as', pending.PKG, 'ls', '-1', 'files')
        (self.out / ('manual-absent-' + phase + '.txt')).write_text(listing + '\n')
        bases = [pending.MANUAL]
        if phase == 'initial':
            bases.append(pending.AUTO)
        else:
            need(pending.AUTO in listing.splitlines(), 'Missing committed autosave')
        need(not set(listing.splitlines()) & {base + suffix for base in bases for suffix in ('', '.bak', '.tmp')}, 'Unexpected initial/manual save')

    def background_resume(self, pid):
        resumed = super().background_resume(pid)
        need(resumed == pid, 'Background changed process')
        action = self.back.action_record('end_after_first', self.ref['points']['end_after_first'], pid, False)
        self.resumed = self.sample('background-resume', 'after', pid, action, 'hud')
        return resumed

    def finish(self, pid):
        need(tuple(self.actions) == contract.ACTIONS, 'Wrong active action sequence')
        self.focus(pid, 'final')
        events = self.qa.string('logcat', '-d', '-b', 'events', '-v', 'brief')
        log = self.qa.string('logcat', '-d', '-v', 'brief')
        (self.out / 'events.txt').write_text(events + '\n')
        (self.out / 'final-logcat.txt').write_text(log + '\n')
        need(not any(pending.PKG in line and re.search(r'am_crash|am_anr', line) for line in events.splitlines()) and not pending.FAIL.search(log), 'Runtime failure')
        need(self.qa.pid() == pid, 'Final PID changed')
        return dict(actions=self.records, resumed=self.resumed, focus=self.focus_proof.manifest(self.out),
                    terminal_files=self.back.terminal_receipt(self.out))


def replay(root, admitted, ref, guard, legacy, *, require_metrics=False):
    root = Path(root)
    qa, menu, phase, back, nav, startup, focus = legacy
    need(contract.parse((root / 'admission.json').read_bytes()) == admitted, 'Wrong admitted archive')
    r = contract.parse((root / 'active-calibration-receipt.json').read_bytes())
    need(r['apk_sha256'] == admitted['apk_sha256'] and r['reference_sha256'] == admitted['payload_sha256']['battle-reference.json'], 'Wrong active calibration identity')
    result = contract.replay_saves(root, ref, r)
    original, cold = r['original_pid'], r['cold_pid']
    terminal = r['terminal']
    need(set(terminal['actions']) == set(contract.ACTIONS), 'Missing active actions')
    device = contract.parse((root / 'device.json').read_bytes())
    need('1' in device['qemu'] and 'x86_64' in device['abis'].split(',') and device['sdk'] == '36' and device['page_size'] == '4096' and device['navigation_mode'] == '2' and 'package:' + pending.PKG not in device['initial_packages'].splitlines(), 'Wrong emulator preflight')
    need('Success' in (root / 'install.txt').read_text().splitlines(), 'Missing install receipt')
    startup.validate_startup(contract.parse((root / 'startup-preflight.json').read_bytes()), pending.PKG, '36')
    startup.validate_launches(root, original, cold)
    qa.validate_stopped(root)
    need((root / 'background-pid.txt').read_text().strip() == original, 'Wrong background PID')
    back.background_component((root / 'background-activities.txt').read_text())
    need(terminal['terminal_files'] == back.terminal_receipt(root), 'Wrong terminal receipt')
    component = (root / 'launcher.txt').read_text().strip()
    need(component.startswith(pending.PKG + '/'), 'Wrong launcher')
    expected_focus = {'focus-final.json': cold}
    expected_png = set()
    def sample(name, stage, pid, action, record, surface, dispatch=False):
        need(record['surface'] == surface, 'Wrong sampled surface')
        path = root / (name + '-' + stage + '.png')
        expected_png.add(path.name)
        audit_capture(path, record['sha256'])
        for suffix in ('layout', 'before-capture', 'after-capture', 'verified'):
            filename = 'focus-' + name + '-' + stage + '-' + suffix + '.json'
            expected_focus[filename] = pid
            f = contract.parse((root / filename).read_bytes())
            back.require_foreground(f, component)
            need(nav.check(f['windows'], action) == record['bars'], 'Navigation mismatch')
        layout_path = root / (name + '-' + stage + '-layout.log')
        verified_path = root / (name + '-' + stage + '-verified.log')
        need(admission.file_sha(layout_path) == record['layout_sha256'] and admission.file_sha(verified_path) == record['verified_sha256'], 'Layout log digest mismatch')
        raw = layout_path.read_text()
        current = verified_path.read_text()
        need(not pending.FAIL.search(raw + current), 'Runtime error in sampled log')
        windows = contract.parse((root / ('focus-' + name + '-' + stage + '-verified.json')).read_bytes())['windows']
        if surface == 'home':
            row = menu.latest(raw, pid)
            need(row == menu.latest(current, pid) and row['screen'] == 'home', 'Home geometry mismatch')
            hit = menu.geometry(row, windows)['continue']
            need(not hit['disabled'] and pending.point_in(action['physical'], hit['hit']), 'Wrong home input')
        elif surface == 'hud':
            row = phase.latest(raw, pid)
            need(row == phase.latest(current, pid), 'HUD geometry mismatch')
            pending.checked_geometry(row, record['bars'], False, action['physical'] if dispatch else None, CONTROLS.get(name) if dispatch else None)
        if surface == 'command':
            receipt = measured_command.latest(raw, pid)
            need(receipt == measured_command.latest(current, pid) == record['command_geometry'],
                 'Command geometry receipt mismatch')
            measured_command.checked(receipt, record['bars'], action['physical'] if dispatch else None,
                                     name if dispatch else None)
            need(guard.verify(path) == record['command_match'], 'Command image proof mismatch')
        else:
            need(record['command_match'] is None and record['command_geometry'] is None, 'Unexpected command proof')
    for i, name in enumerate(contract.ACTIONS):
        pid = original if i < 6 else cold
        path = root / (name + '-active-action.json')
        need(admission.file_sha(path) == terminal['actions'][name], 'Action receipt digest mismatch')
        row = contract.parse(path.read_bytes())
        action = back.action_record(name, ref['points'][name], pid, False)
        need(row['action'] == action, 'Wrong active action coordinates')
        sample(name, 'before', pid, action, row['before'], BEFORE[name], True)
        dispatch_name = 'focus-' + name + '-dispatch.json'
        expected_focus[dispatch_name] = pid
        f = contract.parse((root / dispatch_name).read_bytes())
        back.require_foreground(f, component)
        need(nav.check(f['windows'], action) == row['before']['bars'], 'Wrong dispatch navigation')
        dispatch_path = root / (name + '-dispatch.log')
        need(admission.file_sha(dispatch_path) == row['dispatch_sha256'], 'Dispatch log digest mismatch')
        current = dispatch_path.read_text()
        need(not pending.FAIL.search(current), 'Runtime failure at dispatch')
        previous = (root / (name + '-before-verified.log')).read_text()
        if BEFORE[name] == 'home':
            need(menu.latest(current, pid) == menu.latest(previous, pid), 'Home dispatch geometry mismatch')
        elif BEFORE[name] == 'hud':
            need(phase.latest(current, pid) == phase.latest(previous, pid), 'HUD dispatch geometry mismatch')
        if BEFORE[name] == 'command':
            receipt = measured_command.latest(current, pid)
            need(receipt == row['before']['command_geometry'], 'Command dispatch geometry mismatch')
            measured_command.checked(receipt, row['before']['bars'], action['physical'], name)
            sample(name, 'confirm', pid, action, row['confirm'], 'command', True)
            need(row['confirm']['bars'] == row['before']['bars'] and
                 row['confirm']['command_geometry'] == receipt, 'Wrong command confirmation geometry')
        else:
            need(row['confirm'] is None, 'Unexpected command confirmation')
        sample(name, 'after', pid, action, row['after'], AFTER[name])
        need(row['after']['bars'] == row['before']['bars'], 'Navigation changed across action')
        if name == 'menu_after_first':
            need(row['after']['command_geometry']['count'] > measured_command.count(current, pid),
                 'No fresh command receipt after opening')
        if name in ('menu_after_first', 'resume'):
            need(row['before']['sha256'] != row['after']['sha256'], 'No navigation change')
    action = back.action_record('end_after_first', ref['points']['end_after_first'], original, False)
    sample('background-resume', 'after', original, action, terminal['resumed'], 'hud')
    need({p.name for p in root.glob('*.png')} == expected_png, 'Wrong active capture inventory')
    need({p.name for p in root.glob('*-active-action.json')} == {n + '-active-action.json' for n in contract.ACTIONS}, 'Wrong active action file inventory')
    focus.audit(root, terminal['focus'], expected_focus, pending.PKG)
    back.require_foreground(contract.parse((root / 'focus-final.json').read_bytes()), component)
    events = (root / 'events.txt').read_text(); log = (root / 'final-logcat.txt').read_text()
    need(not any(pending.PKG in line and re.search(r'am_crash|am_anr', line) for line in events.splitlines()) and not pending.FAIL.search(log), 'Runtime failure in terminal evidence')
    result.update(status='ACTIVE_CALIBRATION_REPLAYED_NOT_CERTIFIED', actions=len(contract.ACTIONS), captures=len(expected_png))
    result["metrics"] = metrics.replay_receipt(root,r,[(n,original if i<6 else cold) for i,n in enumerate(contract.ACTIONS)],required=require_metrics)
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('mode', choices=('collect', 'replay'))
    p.add_argument('archive', type=Path); p.add_argument('--native-archive', type=Path, required=True)
    p.add_argument('--archive-sha256', required=True); p.add_argument('--archive-size', type=int, required=True)
    p.add_argument('--build-harness', required=True); p.add_argument('--legacy-root', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    args = p.parse_args()
    admitted = admission.admit(args.archive, archive_sha256=args.archive_sha256, archive_size=args.archive_size, build_harness=args.build_harness)
    with zipfile.ZipFile(args.archive) as z:
        raw = z.read('battle-reference.json'); proof = z.read('native-archive-content.json')
        need(admission.sha(raw) == admitted['payload_sha256']['battle-reference.json'] and admission.sha(proof) == admitted['payload_sha256']['native-archive-content.json'], 'Build inputs changed after admission')
    ref = contract.parse(raw); contract.check_reference(ref)
    guard = command.CommandGuard(command.load_templates(args.native_archive, admitted, contract.parse(proof)), ref)
    legacy = pending.load_legacy(args.legacy_root)
    if args.mode == 'replay':
        print(json.dumps(replay(args.out, admitted, ref, guard, legacy, require_metrics=True), indent=2, sort_keys=True))
        return
    args.out.mkdir(parents=True, exist_ok=False)
    pending.write_json(args.out / 'admission.json', admitted)
    with tempfile.TemporaryDirectory(prefix='tarvoka-active-') as tmp:
        apk = Path(tmp) / admission.APK
        with zipfile.ZipFile(args.archive) as z, z.open(admission.APK) as source, apk.open('xb') as dest:
            shutil.copyfileobj(source, dest)
        need(admission.file_sha(apk) == admitted['apk_sha256'], 'APK changed after admission')
        device = ActiveDevice(args.out, apk, legacy, guard, ref)
        device.setup()
        device.metrics=metrics.Probe(args.out,device.qa.adb,device.qa.pid)
        result = contract.run(device, ref)
        result["metrics_sha256"]=admission.file_sha(args.out/"metrics/samples.json")
        result.update(apk_sha256=admitted['apk_sha256'], reference_sha256=admitted['payload_sha256']['battle-reference.json'])
        pending.write_json(args.out / 'active-calibration-receipt.json', result)
        print(result['status'])


if __name__ == '__main__':
    main()
