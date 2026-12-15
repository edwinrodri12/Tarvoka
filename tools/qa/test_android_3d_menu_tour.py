"""Synthetic menu replay fixtures. No ADB, native menu or device approval."""
import base64
import json
from pathlib import Path
import re
import shutil
import tempfile
from types import SimpleNamespace
import unittest

from PIL import Image, ImageDraw
import android_3d_menu_tour as m


class Legacy:
    def __init__(self):
        self.qa = SimpleNamespace(PKG='com.edwinrodri12.tarvoka.playableqa', AUTO='tarvoka_autosave_v1.json', MANUAL='tarvoka_battle_v1.json')
        self.MENU = re.compile(r'MENU (\d+) (.+)')
        self.NATIVE = re.compile(r'NATIVE (\d+)')
        self.ROUTES = m.ROUTES
        self.component = self.qa.PKG + '/.Game'
        self.pid = '11'
        self.cold = '22'
        self.windows = 'visible navigation'
        self.b = {'navigationBars': {'rect': [0,1014,2280,1080]}}

    def modules(self):
        return (self.qa,self, self,self,self,None,self)

    def latest(self,log,pid):
        rows=[self.MENU.fullmatch(l) for l in log.splitlines() if self.MENU.fullmatch(l)]
        m.need(rows and all(x.group(1)==pid for x in rows),'PID mismatch')
        return json.loads(rows[-1].group(2))

    def geometry(self,row,windows):
        self.bars(windows)
        return {'continue': {'disabled': False, 'hit':[100,300,300,450]}}

    def bars(self,windows):
        m.need(windows==self.windows,'Wrong navigation')
        return self.b

    def check(self,windows,action):
        self.bars(windows); x,y=action['physical']
        m.need(8<=x<=2272 and 8<=y<=1006,'Unsafe physical point')
        return self.b

    def validate(self,f,pid,package):
        m.need(f['pid']==pid and package==self.qa.PKG,'Focus PID mismatch')

    def require_foreground(self,f,component):
        m.need(f['activities']==component,'Wrong foreground')

    def validate_slots(self,record):
        for row in record.values():
            m.need(m.admission.sha(base64.b64decode(row['bytes'],validate=True))==row['sha256'],'Slot digest mismatch')

    def next_action(self,row,windows,target):
        self.bars(windows)
        if row['screen']=='home' and row['scroll_y']==0 and target=='story':
            return {'kind':'scroll','points':[300,800,300,300,450]}
        return {'kind':'tap','points':[200,370]}

    def reset_action(self,row,windows):
        self.bars(windows);m.need(row['scroll_y']>0,'Already reset')
        return {'kind':'scroll','points':[300,300,300,800,450]}

    def fixture(self,root):
        folder=root/'safe-menu';folder.mkdir()
        focus={'pid':self.pid,'activities':self.component,'windows':self.windows}
        def write(path,data):path.write_text(json.dumps(data))
        def row(screen,scroll=0):return dict(screen=screen,scroll_y=scroll)
        def line(r,pid=self.pid):return 'MENU '+pid+' '+json.dumps(r)+'\n'
        hist='NATIVE '+self.pid+'\n'+line(row('home'))
        (root/'launcher.txt').write_text(self.component+'\n')
        write(folder/'ready-focus.json',focus);(folder/'ready.log').write_text(hist)
        raw=b'pref fixture';slot={'tarvoka_display_preferences_v1.cfg':{'bytes':base64.b64encode(raw).decode(),'sha256':m.admission.sha(raw)}}
        for name in ('before','after'):write(folder/f'slots-{name}.json',slot)
        # Different decoded pixels inside the app, unchanged nav bar.
        images=[]
        for i in range(2):
            im=Image.new('RGB',(2280,1080),(12,22,30));ImageDraw.Draw(im).rectangle((20+i*100,30,80+i*100,90),fill=(200,100,50));p=root/f'template{i}.png';im.save(p);images.append(p)
        actions=[('home','story','home',1,False)]
        for screen,target,destination in self.ROUTES:actions.append((screen,target,destination,1,False))
        actions.append(('home','reset','home',0,True))
        current=row('home')
        for i,(screen,target,destination,scroll,reset) in enumerate(actions):
            d=folder/f'{i:02d}';d.mkdir()
            action=self.reset_action(current,self.windows) if reset else self.next_action(current,self.windows,target)
            m.need(current['screen']==screen,'Bad test route')
            write(d/'action.json',dict(screen=screen,target=target,destination=destination,**action))
            for key in ('before','dispatch','after'):write(d/(key+'-focus.json'),focus)
            (d/'before.log').write_text(hist);(d/'dispatch.log').write_text(hist)
            current=row(destination,scroll);hist+=line(current);(d/'after.log').write_text(hist)
            shutil.copyfile(images[i%2],d/'before.png');shutil.copyfile(images[(i+1)%2],d/'after.png')
        write(folder/'routes.json',dict(actions=len(actions),route_taps=14,pid=self.pid))
        (root/'home-final-dispatch-layout.log').write_text(hist)
        write(root/'focus-home-dispatch.json',focus)
        write(root/'home-tap.json',dict(name='home',pid=self.pid,physical=[200,370]))
        (root/'final-logcat.txt').write_text(hist+'NATIVE '+self.cold+'\n'+line(row('home'),self.cold))
        for p in images:p.unlink()

    def run_routes(self,root,pid,component):
        m.need(pid==self.pid and component==self.component,'Wrong collect identity');self.fixture(root)


class Tour(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.legacy=Legacy()
        self.receipt={'original_pid':'11','cold_pid':'22','menu_tour_sha256':m.collect(self.root,'11',self.legacy.component,self.legacy.modules())}

    def verify(self,refresh=False):
        receipt=dict(self.receipt)
        if refresh:receipt['menu_tour_sha256']=m.inventory(self.root/'safe-menu')[1]
        return m.replay(self.root,receipt,self.legacy.modules(),required=True)

    def test_full_route_and_scope(self):
        r=self.verify();self.assertEqual(r['route_taps'],14);self.assertEqual(r['scroll_actions'],2);self.assertEqual(len(r['screens']),8)
        self.assertEqual(r['verified_focus_phases'],49);self.assertTrue(r['unchanged_slots']);self.assertTrue(r['bound_to_battle_entry'])
        self.assertFalse(r['native_dialogs_certified']);self.assertFalse(r['production_approved'])

    def test_hash_and_inventory(self):
        p=self.root/'safe-menu/00/after.png';p.write_bytes(p.read_bytes()+b'changed')
        with self.assertRaises(ValueError):self.verify()
        (self.root/'safe-menu/extra').write_text('x')
        with self.assertRaises(ValueError):self.verify(refresh=True)

    def test_semantic_corruption(self):
        # Even with refreshed hashes, an invalid focus, slot or route fails.
        changes=[('safe-menu/00/action.json',{'target':'exit'}),('safe-menu/00/dispatch-focus.json',{'pid':'22'}),('safe-menu/slots-after.json',{}),('home-tap.json',{'physical':[900,900]}),('safe-menu/slots-before.json',{'tarvoka_autosave_v1.json':{'bytes':'eA==','sha256':m.admission.sha(b'x')}})]
        for rel,patch in changes:
            p=self.root/rel;old=p.read_bytes();r=json.loads(old);r.update(patch) if patch else r.clear();p.write_text(json.dumps(r))
            with self.subTest(rel=rel),self.assertRaises(ValueError):self.verify(refresh=True)
            p.write_bytes(old)
        p=self.root/'safe-menu/00/after.log';old=p.read_bytes();p.write_text(p.read_text()+'MENU 11 {"screen":"wrong"}\n')
        with self.assertRaises(ValueError):self.verify(refresh=True)
        p.write_bytes(old)
        p=self.root/'safe-menu/00/after.png';p.write_bytes((p.parent/'before.png').read_bytes())
        with self.assertRaises(ValueError):self.verify(refresh=True)

    def test_required_evidence(self):
        self.assertIsNone(m.replay(self.root/'absent',{},self.legacy.modules()))
        with self.assertRaises(ValueError):m.replay(self.root/'absent',{},self.legacy.modules(),required=True)
        with self.assertRaises(ValueError):m.replay(self.root,{'original_pid':'11','cold_pid':'22'},self.legacy.modules())


if __name__=='__main__':unittest.main()
