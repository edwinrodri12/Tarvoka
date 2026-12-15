import json
import tempfile
import unittest
from pathlib import Path
from android_api36_audio_touch import FIELDS, DEFAULTS, STEPS, PROTECTED, load_reference, point, parse_config, settle_sound_install
from android_battle_startup import settle_install
import subprocess


class UnifiedSoundTouchContract(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.rects={'settings':[.08,.65,.32,.74],'sound':[.80,.10,.99,.18],
                    'back':[.90,.015,.99,.095],'apply':[.02,.63,.48,.70]}
        for i,key in enumerate(FIELDS):
            y=.25+i*.09
            self.rects[key+'_slider']=[.10,y,.39,y+.065]
            self.rects[key+'_label']=[.40,y,.46,y+.065]

    def load(self):
        p=self.root/'ref.json'
        p.write_text(json.dumps({'schema':3,'canvas':[1520,720],'physical':[2280,1080],'physical_safe':[0,0,2280,1014],'logical_safe':[0,0,1520,676],'rects':self.rects}))
        return load_reference(p)

    def test_geometry(self):
        rects=self.load()
        for key in FIELDS:
            low,high=point(rects,key+'_low'),point(rects,key+'_high')
            self.assertEqual(low[1],high[1])
            self.assertGreater(high[0]-low[0],600)
        self.assertGreater(point(rects,'apply')[1],point(rects,'ambience_high')[1])

    def test_exact_minimum_serialization_and_undersize(self):
        # Six decimal normalized coordinates can reconstruct 44px as 43.99992px.
        self.rects['apply'] = [.02, .63, .48, round(.63 + 44/720, 6)]
        self.load()
        self.rects['apply'][3] = round(.63 + 43.99/720, 6)
        with self.assertRaisesRegex(ValueError, 'Control too small: apply'):
            self.load()
        self.rects['apply'][3] = round(.63 + 43/720, 6)
        with self.assertRaisesRegex(ValueError, 'Control too small: apply'):
            self.load()

    def test_malformed_geometry(self):
        for key,bad in [('music_slider',self.rects['master_slider']),('apply',[.02,.3,.48,.37]),
                        ('effects_label',[.15,.43,.22,.49]),('back',[.1,.015,.19,.095]),
                        ('master_slider',[False,.25,.39,.315])]:
            saved=self.rects[key]
            self.rects[key]=bad
            with self.subTest(key=key),self.assertRaises(ValueError):
                self.load()
            self.rects[key]=saved
        del self.rects['music_label']
        with self.assertRaises(ValueError):
            self.load()

    def test_eight_independent_transactions(self):
        previous=DEFAULTS
        visited=[]
        for control,values in STEPS:
            field,endpoint=control.rsplit('_',1)
            index=FIELDS.index(field)
            self.assertEqual([i for i in range(4) if previous[i]!=values[i]],[index])
            self.assertEqual(values[index],0 if endpoint=='low' else 100)
            visited.append((field,endpoint))
            previous=values
        self.assertEqual(set(visited),{(k,e) for k in FIELDS for e in ('low','high')})
        self.assertEqual(len(visited),8)
        self.assertTrue(all(a!=b for a,b in zip(DEFAULTS,previous)))

    def test_strict_schema(self):
        base='[audio]\nversion=2\nmaster=100\nmusic=0\neffects=100\nambience=0\n'
        self.assertEqual(parse_config(base.encode()),STEPS[-1][1])
        for raw in (b'',base.replace('version=2','version=1').encode(),
                    base.replace('master=100','master=101').encode(),
                    base.replace('music=0','music=00').encode(),
                    base.replace('effects=100','effects=true').encode(),
                    base.replace('ambience=0','ambience=0.0').encode(),
                    base.replace('music=0\n','').encode(),(base+'master=100\n').encode(),
                    (base+'[extra]\nx=1\n').encode()):
            with self.subTest(raw=raw),self.assertRaises(ValueError):
                parse_config(raw)

    def test_protected_legacy_profiles(self):
        self.assertEqual(len(PROTECTED),15)
        self.assertEqual(len(set(PROTECTED)),15)
        for key in ('tarvoka_audio_v1.cfg','tarvoka_sfx_v1.cfg'):
            for suffix in ('','.bak','.tmp'):
                self.assertIn(key+suffix,PROTECTED)

    def test_startup_preserves_exact_gate(self):
        calls=[]
        def adb(*args,**kw):
            calls.append((args,kw))
            return b'All broadcast queues are idle!'
        def string(*args):
            return {('shell','pidof','test.game'):'',
                    ('shell','getprop','sys.boot_completed'):'1',
                    ('shell','getprop','init.svc.bootanim'):'stopped',
                    ('shell','dumpsys','window','displays'):'mCurrentFocus=Window{home}'}[args]
        settle_sound_install(self.root,'test.game',adb,string,lambda _:None,settle_install)
        self.assertEqual(calls,[(('shell','am','wait-for-broadcast-idle'),{'timeout':120})])
        self.assertEqual(len(json.loads((self.root/'startup-preflight.json').read_text())['samples']),3)

    def test_startup_fails_closed(self):
        def adb(*args,**kw):
            raise subprocess.TimeoutExpired(args,kw['timeout'])
        with self.assertRaises(subprocess.TimeoutExpired):
            settle_sound_install(self.root,'test.game',adb,lambda *_:self.fail('sample after timeout'),lambda _:None,settle_install)
        self.assertEqual(json.loads((self.root/'sound-startup-wait.json').read_text())[0]['status'],'timeout')


if __name__=='__main__':
    unittest.main()
