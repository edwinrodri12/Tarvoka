"""Synthetic fixtures only. Never native or Android proof."""
import copy
import io
import json
import unittest
import zipfile
from PIL import Image, ImageDraw
import verify_3d_back_archive as v
from test_verify_converged_native_archive import Audit, encoded, png


def training_states():
    before=dict(version=1,winner=-1,faction=0,terrain=[['plain']*10 for _ in range(8)],units=[
        {'id':k,'pos':p,'moved':False,'hp':10} for k,p in [('A',[1,2]),('B',[1,5]),('X',[8,2]),('Y',[8,5])]])
    a=copy.deepcopy(before);a['units'][0].update(pos=[2,2],moved=True)
    b=copy.deepcopy(a);b['units'][1].update(pos=[2,5],moved=True)
    return dict(baseline=before,after_a=a,after_b=b)


def calibration(index):
    image=Image.new('RGB',(1520,720),(8,18,28))
    ImageDraw.Draw(image).rectangle((index*20,20,index*20+30,60),fill=(220,100,60))
    out=io.BytesIO();image.save(out,format='PNG');return out.getvalue()


class BackAudit(unittest.TestCase):
    def setUp(self):
        self.base=Audit();self.base.setUp();self.addCleanup(self.base.doCleanups)
        self.files=dict(self.base.files)
        self.files['reference-layout.json']=encoded(v.LAYOUT)
        self.files['test_android_pending_order_reference.log']+=v.BACK+'\n'
        pending=json.loads(self.files['android-pending-3d.json']);pending.update(training_states())
        self.files['android-pending-3d.json']=encoded(pending)
        self.files.update({'desktop-3d-calibration/'+tag+'.png':calibration(i) for i,tag in enumerate(sorted(v.CAPTURES))})

    def verify(self,files):
        with zipfile.ZipFile(self.base.path,'w',zipfile.ZIP_DEFLATED) as z:
            for name,data in files.items():z.writestr(name,data)
        return v.verify(self.base.path,harness=self.base.harness,source=self.base.source,tree=self.base.tree,count=self.base.count)

    def test_positive_fixture(self):
        result=self.verify(self.files)
        self.assertEqual(result['status'],'PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY')
        self.assertEqual(len(result['desktop_calibration_sha256']),16)
        self.assertTrue(result['native_back_receipt'])
        self.assertFalse(result['android_physical_calibration_approved'])
        self.assertFalse(result['production_approved'])

    def test_rejections(self):
        pending='android-pending-3d.json';active='android-active-3d.json'
        cases=[('wrong layout',{'reference-layout.json':encoded({**v.LAYOUT,'desktop_only':False})}),
               ('missing Back',{'test_android_pending_order_reference.log':self.base.files['test_android_pending_order_reference.log']}),
               ('duplicate Back',{'test_android_pending_order_reference.log':self.files['test_android_pending_order_reference.log']+v.BACK+'\n'}),
               ('wrong PNG dimensions',{'desktop-3d-calibration/active_home.png':png((1280,720))}),
               ('uniform PNG',{'desktop-3d-calibration/active_home.png':png((1520,720))}),
               ('unchanged pixels',{'desktop-3d-calibration/active_command.png':self.files['desktop-3d-calibration/active_battle_first.png']}),
               ('unexpected frame',{'desktop-3d-calibration/extra.png':calibration(30)})]
        for name,key,mutate in [
            ('unsafe bar',active,lambda r:r['points'].update(home=[.5,1010/1080])),
            ('rounded into bar',active,lambda r:r['points'].update(home=[.5,1005.8/1080])),
            ('unsafe edge',active,lambda r:r['points'].update(home=[7/2280,.5])),
            ('wrong move',pending,lambda r:r['after_a']['units'][0].update(pos=[3,2])),
            ('not moved',pending,lambda r:r['after_a']['units'][0].update(moved=False)),
            ('unrelated damage',pending,lambda r:r['after_b']['units'][2].update(hp=9)),
            ('modified terrain',pending,lambda r:r['after_a']['terrain'][0].__setitem__(0,'mountain')),
            ('duplicate ID',pending,lambda r:r['after_b']['units'][2].update(id='A')),
            ('extra unit attribute',pending,lambda r:r['after_a']['units'][0].update(hp=9))]:
            r=json.loads(self.files[key]);mutate(r);cases.append((name,{key:encoded(r)}))
        for name,delta in cases:
            with self.subTest(name=name),self.assertRaises(ValueError):
                self.verify({**self.files,**delta})
        self.assertEqual(len(cases),16)
        with self.assertRaises(ValueError):
            v.safe_reference(self.files[pending],'pending',expected_sha256='0'*64)


if __name__=='__main__':
    unittest.main()
