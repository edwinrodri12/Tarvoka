"""Test orchestration and geometry with fixtures; never execute ADB here."""
import copy
import unittest
import collect_android_3d_calibration as c


class FakeDevice:
    def __init__(self,fail=None):
        self.fail=fail;self.actions=[];self.events=[];self.state=b'baseline'
    def launch(self,stage):
        self.events.append(stage)
        return '11' if stage=='initial' or self.fail=='cold_pid' else '22'
    def action(self,name,pid,point):
        self.actions.append((name,pid,point))
        if name=='confirm_a':self.state=b'after_a'
        if name=='confirm_b':self.state=b'after_b'
        if name==self.fail:self.state=b'bad'
    def wait_save(self,name,expected):
        if self.state!=name.encode():raise ValueError('State mismatch')
        return self.state
    def unchanged(self,name,expected):
        if self.state!=expected:raise ValueError('Unchanged checkpoint failed '+name)
        self.events.append(name)
    def background_resume(self,pid):
        self.events.append('background')
        return '22' if self.fail=='resume_pid' else pid
    def stop(self):self.events.append('stopped')
    def finish(self,pid):return {'pid':pid,'actions':[row[0] for row in self.actions]}


def reference():
    return dict(points={k:[.25,.5] for k in c.ACTIONS},baseline={},after_a={},after_b={})


def geometry(pending=False):
    controls={'end_turn_button':[1300,600,120,44],'menu_button':[1400,20,70,44],'objective_button':[20,20,70,44]}
    if pending:controls['order_cancel']=[1250,500,70,44]
    return {'snapshot':'1,0,0,2280,1080,0,0,2280,1014','viewport':[0,0,1520,720],
            'safe':[0,0,1520,1006/1.5],'hud':[0,0,1520,1006/1.5],'controls':controls}


BARS={'navigationBars':{'rect':[0,1014,2280,1080]}}


class Calibration(unittest.TestCase):
    def test_complete_sequence_not_approval(self):
        d=FakeDevice();r=c.run_sequence(d,reference())
        self.assertEqual(tuple(row[0] for row in d.actions),c.ACTIONS)
        self.assertEqual([row[1] for row in d.actions],['11']*9+['22']*5)
        self.assertIn('resumed-a',d.events);self.assertIn('stopped-pending-b',d.events)
        self.assertEqual(r['status'],'CALIBRATION_COLLECTED_NOT_CERTIFIED')
        for key in ('runtime_approved','visual_approved','physical_device_approved','production_approved'):
            self.assertIs(r[key],False)
    def test_menu_tour_precedes_first_battle_input(self):
        d=FakeDevice();called=[]
        def tour(pid):
            self.assertEqual(pid,'11');self.assertEqual(d.events,['initial']);self.assertFalse(d.actions)
            called.append(pid)
        c.run_sequence(d,reference(),before_home=tour)
        self.assertEqual(called,['11'])
        failed=FakeDevice()
        def reject(pid):raise ValueError('Menu tour failed')
        with self.assertRaises(ValueError):c.run_sequence(failed,reference(),before_home=reject)
        self.assertFalse(failed.actions)
    def test_sequence_rejects(self):
        for failure in ('preview_a','cancel_a','unselected_b_dest','confirm_b','resume_pid','cold_pid'):
            with self.subTest(failure=failure),self.assertRaises(ValueError):c.run_sequence(FakeDevice(failure),reference())
    def test_geometry(self):
        r=c.checked_geometry(geometry(),BARS,False,[2000,925],'end_turn_button')
        self.assertEqual(r['end_turn_button'],[1950,900,2130,966])
        c.checked_geometry(geometry(True),BARS,True)
        c.checked_geometry(geometry(),BARS,False,[700,500])
    def test_geometry_rejections(self):
        cases=[('mode',dict(snapshot='1,0,0,2280,1014,0,0,2280,1014'),BARS,False,None,None),
               ('canvas',dict(viewport=[0,0,1280,720]),BARS,False,None,None),
               ('bar',{}, {'navigationBars':{'rect':[0,1000,2280,1080]}},False,None,None),
               ('projection',dict(safe=[0,0,1520,720]),BARS,False,None,None),
               ('hud',dict(hud=[0,0,1520,720]),BARS,False,None,None),
               ('pending',{},BARS,True,None,None),('wrong control',{},BARS,False,[700,500],'end_turn_button'),
               ('map overlap',{},BARS,False,[2000,925],None),('unsafe tap',{},BARS,False,[700,1006],None)]
        for name,patch,bars,pending,point,control in cases:
            with self.subTest(name=name),self.assertRaises(ValueError):c.checked_geometry({**geometry(),**patch},bars,pending,point,control)
        for value in ([1400,20,43,44],[1400,700,70,44],[float('nan'),20,70,44],[True,20,70,44]):
            row=geometry();row['controls']['menu_button']=value
            with self.assertRaises(ValueError):c.checked_geometry(row,BARS,False)
        row=geometry();row['controls'].pop('objective_button')
        with self.assertRaises(ValueError):c.checked_geometry(row,BARS,False)


if __name__=='__main__':unittest.main()
