"""Full pending-order collection/replay with a synthetic isolated device.

This uses the real new adapters and receipt parser. Native touch dispatch,
AndroidX callback and Android focus are simulated, not physical proof.
"""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from PIL import Image

import android_3d_measured_protocol as protocol
import collect_android_3d_calibration as pending
import audit_3d_runtime_calibration as audit
from test_android_3d_measured_protocol import MeasuredLegacy
from test_active_command_guard import native_image, png


class PendingLegacy(MeasuredLegacy):
    def __init__(self, root):
        super().__init__(root)
        self.ref = dict(points={n:[.35,.45] for n in pending.ACTIONS},
                        baseline={'turn':1,'units':[{'id':'A','x':1},{'id':'B','x':1}]},
                        after_a={'turn':1,'units':[{'id':'A','x':2},{'id':'B','x':1}]},
                        after_b={'turn':1,'units':[{'id':'A','x':2},{'id':'B','x':2}]})
        self.ref['points']['end_initial']=[1370/1520,622/720]
        self.last_row = None
        self.last_row_pid = None
        self.preview_frame = png(native_image((100,110,145)).resize((2280,1080),Image.Resampling.BILINEAR))
    def log(self):
        super().log()
        if self.surface=='hud':
            if self.row != self.last_row or self.current != self.last_row_pid:
                self.histories[self.current].append(self.line('TARVOKA_SAFE_HUD_3D',self.row))
                self.last_row=json.loads(json.dumps(self.row));self.last_row_pid=self.current
        return '\n'.join(self.histories[self.current])+'\n'
    def string(self,*args):
        if args==('shell','settings','get','secure','navigation_mode'):return '2'
        return super().string(*args)
    def adb(self,*args):
        if args==('exec-out','screencap','-p') and 'order_cancel' in self.row['controls']:return self.preview_frame
        return super().adb(*args)
    def record(self,name,point,pid,cancel,*,edge=False):
        if name=='cancel_a' and cancel and edge:return dict(name=name,physical=None,pid=pid,method='androidx_edge',swipe=[2240,540,1940,540,450])
        return super().record(name,point,pid,cancel)
    def dispatch(self,action,adb,pid):
        if pid()!=action['pid']:raise ValueError('Wrong synthetic PID')
        name=action['name'];self.calls.append(name)
        if name in ('home','home_cold'):self.surface='hud'
        if name in ('preview_a','restage_a','preview_b','restage_b'):
            self.row['controls']['order_cancel']=[1250,500,70,44]
        if name in ('cancel_a','confirm_a','confirm_b'):
            self.row['controls'].pop('order_cancel')
        if name=='cancel_a':self.histories[self.current].append(f'I/TARVOKA_BACK_BRIDGE ({self.current}): committed')
        if name in ('end_initial','confirm_a','confirm_b'):
            key={'end_initial':'baseline','confirm_a':'after_a','confirm_b':'after_b'}[name]
            self.slots[pending.AUTO]=json.dumps(self.ref[key],sort_keys=True).encode()
    def confirm_stopped(self,root):
        super().confirm_stopped(root);self.row['controls'].pop('order_cancel',None)
    def modules(self):
        qa,menu,phase,back,nav,startup,focus=super().modules()
        def edge_before(root,pid,windows,log):
            protocol.verify_terminal_back(log,pid,0);(root/'edge-before-log.txt').write_text(log);return [2200,0,2280,1080]
        def edge_after(root,pid,log):
            protocol.verify_terminal_back(log,pid,1);(root/'edge-after-log.txt').write_text(log)
            if (root/'cancel_a-before.png').read_bytes()==(root/'cancel_a-after.png').read_bytes():raise ValueError('No visible synthetic change')
            return dict(callback_count=1,after_log_sha256=pending.admission.file_sha(root/'edge-after-log.txt'))
        def edge_replay(root,pid,windows):
            log=(root/'edge-after-log.txt').read_text();protocol.verify_terminal_back(log,pid,1)
            return dict(region=[2200,0,2280,1080],callback_count=1,after_log_sha256=pending.admission.file_sha(root/'edge-after-log.txt'))
        back.edge_precheck=edge_before;back.edge_aftercheck=edge_after;back.replay_edge_dispatch=edge_replay
        return qa,menu,phase,back,nav,startup,focus


class PendingIntegration(unittest.TestCase):
    def test_full_measured_pending_and_replay(self):
        with tempfile.TemporaryDirectory() as tmp, patch('time.sleep'):
            root=Path(tmp);fake=PendingLegacy(root);fake.setup_files()
            admitted=dict(source_commit=protocol.SOURCE,source_tree=protocol.TREE,apk_sha256='a'*64,payload_sha256={'pending-reference.json':'b'*64})
            pending.write_json(root/'admission.json',admitted)
            dev=pending.Device(root,root/'fixture.apk',fake.modules(),measured=True);dev.component=fake.component
            receipt=pending.run_sequence(dev,fake.ref)
            receipt.update(apk_sha256='a'*64,reference_sha256='b'*64,surface_protocol=protocol.MODE)
            pending.write_json(root/'calibration-receipt.json',receipt)
            result=audit.replay(root,admitted,fake.ref,fake.modules(),measured=True)
            self.assertEqual(result['surface_protocol'],protocol.MODE)
            self.assertEqual(list(result['actions']),list(pending.ACTIONS))
            self.assertEqual(len(list(root.glob('*.png'))),28)
            self.assertEqual(len(list(root.glob('focus-*.json'))),99)
            self.assertEqual(len(list(root.glob('save-*.json'))),15)
            self.assertFalse(result['production_approved'])
            # A second terminal callback cannot be hidden behind valid
            # earlier edge evidence, even with a refreshed terminal digest.
            path=root/'final-logcat.txt';old=path.read_bytes()
            path.write_bytes(old+b'I/TARVOKA_BACK_BRIDGE (10): committed\n')
            receipt['terminal']['terminal_files']=fake.terminal(root)
            (root/'calibration-receipt.json').write_text(json.dumps(receipt))
            with self.assertRaises(ValueError):audit.replay(root,admitted,fake.ref,fake.modules(),measured=True)
            path.write_bytes(old);receipt['terminal']['terminal_files']=fake.terminal(root)
            (root/'calibration-receipt.json').write_text(json.dumps(receipt))
            self.assertEqual(audit.replay(root,admitted,fake.ref,fake.modules(),measured=True)['status'],'CALIBRATION_REPLAYED_NOT_CERTIFIED')


if __name__=='__main__':unittest.main()
