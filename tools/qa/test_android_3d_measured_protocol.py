"""Exercise new geometry authority with the real collector/replayer and fake ADB."""
import json
import re
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import android_3d_measured_protocol as protocol
import android_3d_surface_receipt as surface
import collect_android_3d_active as active
import collect_android_3d_calibration as pending
import active_lifecycle_contract as contract
from test_collect_android_3d_active import SimulatedLegacy
from test_android_3d_surface_receipt import COMMAND, NATIVE


class MeasuredLegacy(SimulatedLegacy):
    def __init__(self, root, fault=None):
        super().__init__(root)
        self.fault = fault
        self.histories = {}
        self.command_row = json.loads(json.dumps(COMMAND))
        # Reference and receipt coordinates are independently checked.
        for name in ('save','resume'):
            x,y = self.ref['points'][name]
            self.command_row['controls'][name]['rect'] = [x*1520-80,y*720-27,160,54]
        self.menu_regex=re.compile(r'I/godot \(\s*([1-9][0-9]*)\): TARVOKA_SAFE_MENU (.+)')
        self.last_surface = None
        self.previous_pid = None
    def line(self,tag,row=None):
        return f'I/godot ({self.current}): {tag}'+(' '+json.dumps(row,sort_keys=True) if row is not None else '')
    def log(self):
        pid=self.current
        if pid not in self.histories:
            self.histories[pid]=[f'I/TARVOKA_SAFE_INSETS ({pid}): {surface.SNAPSHOT}']
        h=self.histories[pid]
        if self.surface!=self.last_surface or self.previous_pid!=pid:
            if self.last_surface=='hud' and self.previous_pid==pid:h.append(self.line('TARVOKA_SAFE_HUD_3D_HIDDEN'))
            if self.last_surface=='command' and self.previous_pid==pid:h.append(self.line('TARVOKA_SAFE_COMMAND_UNAVAILABLE'))
            if self.surface=='home':h.append(self.line('TARVOKA_SAFE_MENU',{'screen':'home'}))
            elif self.surface=='hud':
                if self.fault!='legacy_only':h.append(self.line('TARVOKA_SAFE_HUD_3D',self.row))
                h.append(self.line('TARVOKA_SAFE_HUD',dict(self.row,controls={})))
            else:
                row=json.loads(json.dumps(self.command_row))
                if self.fault=='disabled':row['controls']['save']['disabled']=True
                if self.fault=='miss':row['controls']['save']['rect']=[900,500,90,54]
                h.append(self.line('TARVOKA_SAFE_COMMAND',row))
            self.last_surface=self.surface;self.previous_pid=pid
        return '\n'.join(h)+'\n'
    def string(self,*args):
        if args[0]=='logcat':
            if '-b' in args:return ''
            if any(x.startswith('--pid=') for x in args):return self.log()
            self.log()
            return '\n'.join(line for h in self.histories.values() for line in h)+'\n'
        return super().string(*args)
    def latest_menu(self,raw,pid):
        rows=[self.menu_regex.fullmatch(l) for l in raw.splitlines() if self.menu_regex.fullmatch(l)]
        if not rows or rows[-1][1]!=pid:raise ValueError('Missing home')
        return json.loads(rows[-1][2])
    def menu_stable(self,pid,component,screen,timeout):
        raw=self.log();return raw,self.latest_menu(raw,pid),self.focus(pid)
    def modules(self):
        modules=super().modules();modules[1].MENU=self.menu_regex
        return modules


def admitted():
    return dict(source_commit=protocol.SOURCE, source_tree=protocol.TREE,
                apk_sha256='a'*64,payload_sha256={'battle-reference.json':'b'*64})


class MeasuredTests(unittest.TestCase):
    def test_full_active_collect_replay_and_terminal_history(self):
        with tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
            root=Path(tmp);fake=MeasuredLegacy(root);fake.setup_files()
            a=admitted();pending.write_json(root/'admission.json',a)
            # Deliberately no image guard: touch authority comes from real
            # measured rects, not the template's appearance.
            d=active.ActiveDevice(root,root/'fixture.apk',fake.modules(),None,fake.ref,measured=True);d.component=fake.component
            r=contract.run(d,fake.ref);r.update(apk_sha256='a'*64,reference_sha256='b'*64,surface_protocol=protocol.MODE)
            pending.write_json(root/'active-calibration-receipt.json',r)
            result=active.replay(root,a,fake.ref,None,fake.modules(),measured=True)
            self.assertEqual((result['actions'],result['captures'],result['surface_protocol']),(8,19,'MEASURED_3D_V1'))
            self.assertFalse(result['visual_approved'])
            self.assertEqual(fake.calls,list(contract.ACTIONS))
            # An otherwise self-consistent old log must not be accepted
            # after a later surface transition. Refresh all affected hashes.
            path=root/'save-before-layout.log';old=path.read_bytes()
            action=root/'save-active-action.json';old_action=action.read_bytes()
            receipt=root/'active-calibration-receipt.json';old_receipt=receipt.read_bytes()
            path.write_bytes((root/'home-before-layout.log').read_bytes())
            record=json.loads(old_action);record['before']['layout_sha256']=active.admission.file_sha(path);action.write_text(json.dumps(record))
            r['terminal']['actions']['save']=active.admission.file_sha(action);receipt.write_text(json.dumps(r))
            with self.assertRaises(ValueError):active.replay(root,a,fake.ref,None,fake.modules(),measured=True)
            path.write_bytes(old);action.write_bytes(old_action);receipt.write_bytes(old_receipt)
            self.assertEqual(active.replay(root,a,fake.ref,None,fake.modules(),measured=True)['actions'],8)
    def test_block_wrong_hud_and_command_before_dispatch(self):
        for fault,expected in [('disabled',['home','end_initial','menu_after_first']),('miss',['home','end_initial','menu_after_first'])]:
            with self.subTest(fault=fault), tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
                root=Path(tmp);fake=MeasuredLegacy(root,fault);fake.setup_files()
                d=active.ActiveDevice(root,root/'fixture.apk',fake.modules(),None,fake.ref,measured=True);d.component=fake.component
                with self.assertRaises(ValueError):contract.run(d,fake.ref)
                self.assertEqual(fake.calls,expected);self.assertNotIn(pending.MANUAL,fake.slots)
        fake=MeasuredLegacy(Path('.'),'legacy_only');fake.surface='hud'
        strict=protocol.bind_legacy(fake.modules())[2]
        with self.assertRaises(ValueError):strict.latest(fake.log(),fake.current)
    def test_candidate_and_terminal_prefix(self):
        protocol.require_candidate(admitted())
        protocol.require_mode(admitted(),True,{'surface_protocol':protocol.MODE})
        with self.assertRaises(ValueError):protocol.require_mode(admitted(),False)
        with self.assertRaises(ValueError):protocol.require_mode(admitted(),True,{})
        with self.assertRaises(ValueError):protocol.require_mode({},False,{'surface_protocol':protocol.MODE})
        for value in ({},dict(source_commit=pending.admission.SOURCE,source_tree=pending.admission.TREE),dict(admitted(),source_tree='a'*40)):
            with self.assertRaises(ValueError):protocol.require_candidate(value)
        fake=MeasuredLegacy(Path('.'));first=fake.log();fake.surface='hud';second=fake.log()
        fake.current='20';fake.surface='home';third=fake.log()
        h=protocol.History(second+third,fake.modules()[1],('10','20'))
        h.check(first,'10');h.check(second,'10');h.check(third,'20')
        with self.assertRaises(ValueError):h.check(first,'10')
        with self.assertRaises(ValueError):h.check(third,'10')
        with self.assertRaises(ValueError):h.check(second+'I/godot (10): TARVOKA_SAFE_HUD_3D_HIDDEN\n','10')


if __name__=='__main__':unittest.main()
