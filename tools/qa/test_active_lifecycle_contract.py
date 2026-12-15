import copy
import json
from pathlib import Path
import tempfile
import unittest
import active_lifecycle_contract as c


def reference():
    ref = dict(schema=1, battle_view='3d', canvas=[1520,720], physical=[2280,1080], points={n:[.5,.5] for n in c.ACTIONS})
    for i, name in enumerate(('initial','after_first','after_second','after_third')):
        ref[name] = dict(version=1, faction=0, winner=-1, units=[dict(id='A', hp=10-i)])
    return ref


class Device:
    def __init__(self, root, fail=None):
        self.root=Path(root); self.fail=fail; self.actions=[]; self.slots={}; self.events=[]
        self.ref=reference()
    def raw(self, name):
        return json.dumps(self.ref[name],sort_keys=True).encode()
    def launch(self, stage):
        self.events.append(stage)
        return '10' if stage=='initial' or self.fail=='cold_pid' else '20'
    def action(self,name,pid,point):
        self.actions.append((name,pid))
        if name=='end_initial': self.slots['auto']=self.raw('after_first')
        if name=='save': self.slots['manual']=self.slots['auto']
        if name=='end_after_first': self.slots['auto']=self.raw('after_second')
        if name=='end_relaunch': self.slots['auto']=self.raw('after_third')
        if self.fail==name: self.slots['auto']=b'{}'
    def wait_save(self,slot,name,state):
        raw=self.slots[slot]; (self.root/('state-'+name+'.json')).write_bytes(raw); return raw
    def checkpoint(self,slot,name):
        raw=self.slots[slot] if self.fail!=name else b'{}'
        (self.root/('checkpoint-'+name+'.json')).write_bytes(raw); return raw
    def manual_absent(self,phase):
        if self.fail=='early_manual': raise ValueError('Early manual save')
        if phase=='initial' and self.slots: raise ValueError('Unexpected initial slot')
        (self.root/('manual-absent-'+phase+'.txt')).write_text('' if phase=='initial' else 'tarvoka_autosave_v1.json\n')
    def background_resume(self,pid):
        return '20' if self.fail=='resume_pid' else pid
    def stop(self): self.events.append('stop')
    def finish(self,pid): return dict(pid=pid)


class ActiveContract(unittest.TestCase):
    def test_sequence_and_replay(self):
        with tempfile.TemporaryDirectory() as root:
            d=Device(root); r=c.run(d,reference())
            self.assertEqual(d.actions,[(n,'10' if i<6 else '20') for i,n in enumerate(c.ACTIONS)])
            self.assertEqual(d.events,['initial','stop','cold'])
            self.assertEqual(len(r['checkpoints']),15)
            self.assertEqual(c.replay_saves(root,reference(),r)['status'],'ACTIVE_SAVE_REPLAY_ONLY')
            self.assertTrue(all(r[k] is False for k in c.FALSE_FLAGS))
    def test_sequence_failures(self):
        for fault in ('home','end_initial','menu_after_first','save','resume','end_after_first','home_relaunch','end_relaunch','saved-manual','stopped-auto','cold-manual','early_manual','resume_pid','cold_pid'):
            with self.subTest(fault=fault), tempfile.TemporaryDirectory() as root, self.assertRaises(ValueError): c.run(Device(root,fault),reference())
    def test_reference_rejections(self):
        for key,value in [('schema',True),('battle_view','2d'),('canvas',[1280,720]),('points',{}),('after_third',reference()['initial'])]:
            with self.subTest(key=key), self.assertRaises(ValueError): c.check_reference({**reference(),key:value})
        for point in ([.5,1005.8/1080],[True,.5],[float('nan'),.5]):
            ref=reference();ref['points']['home']=point
            with self.assertRaises(ValueError):c.check_reference(ref)
    def test_replay_rejects_corruption(self):
        with tempfile.TemporaryDirectory() as root:
            r=c.run(Device(root),reference()); root=Path(root)
            for name,raw in [('state-manual.json',b'{}'),('checkpoint-cold-auto.json',b'{}'),('manual-absent-command.txt',b'tarvoka_autosave_v1.json\ntarvoka_battle_v1.json.tmp\n')]:
                p=root/name; old=p.read_bytes();p.write_bytes(raw)
                with self.assertRaises(ValueError): c.replay_saves(root,reference(),r)
                p.write_bytes(old)
            for patch in (dict(runtime_approved=True),dict(cold_pid='10'),dict(checkpoints={})):
                with self.assertRaises(ValueError):c.replay_saves(root,reference(),{**r,**patch})
            (root/'checkpoint-extra.json').write_bytes(b'{}')
            with self.assertRaises(ValueError):c.replay_saves(root,reference(),r)


if __name__=='__main__': unittest.main()
