import json
from pathlib import Path
import tempfile
import subprocess
import hashlib
import unittest
from PIL import Image, ImageDraw
from android_sound_touch_trial import load_reference, point, parse_config, crop_delta, settle_sound_install
from android_battle_startup import settle_install


class SoundTouchContract(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.ref = {'schema': 1, 'canvas': [1520,720], 'physical': [2280,1080], 'rects': {
            'settings': [.08,.65,.32,.74], 'sound': [.80,.10,.99,.18], 'back': [.90,.015,.99,.095],
            'effects_slider': [.02,.30,.47,.37], 'ambience_slider': [.02,.46,.47,.53],
            'effects_label': [.02,.25,.47,.29], 'ambience_label': [.02,.41,.47,.45]}}

    def load(self):
        path = self.root/'reference.json'
        path.write_text(json.dumps(self.ref))
        return load_reference(path)

    def test_actual_geometry_and_endpoints(self):
        rects = self.load()
        self.assertEqual(point(rects,'settings'),(456,751))
        low, high = point(rects,'effects_low'),point(rects,'effects_high')
        self.assertEqual(low[1],high[1])
        self.assertGreater(high[0]-low[0],950)
        self.assertGreater(point(rects,'ambience_low')[1],low[1])

    def test_bad_reference(self):
        saved = self.ref['rects']['sound']
        for bad in ([.2,.1,.3,.18],[.8,.1,1.1,.18],[.8,.1,.81,.11],[False,.1,.9,.18]):
            self.ref['rects']['sound'] = bad
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.load()
        self.ref['rects']['sound'] = saved
        self.ref['rects']['ambience_slider'] = self.ref['rects']['effects_slider']
        with self.assertRaisesRegex(ValueError,'overlap'):
            self.load()

    def test_config_values_and_rejections(self):
        self.assertEqual(parse_config(b'[audio]\n\nversion=1\neffects=0\nambience=100\n'),(0,100))
        base = '[audio]\nversion=1\neffects=80\nambience=65\n'
        for raw in (b'', b'cat: missing', base.replace('version=1','version="1"').encode(),
                    base.replace('effects=80','effects=101').encode(), base.replace('effects=80','effects=80.0').encode(),
                    base.replace('effects=80','effects=080').encode(), (base+'effects=80\n').encode(),
                    (base+'[extra]\nfoo=1\n').encode(), base.replace('ambience=65','x=65').encode()):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                parse_config(raw)

    def test_crop_detects_change_and_restore(self):
        box = self.load()['effects_label']
        a,b,c = [self.root/(k+'.png') for k in ('a','b','c')]
        image = Image.new('RGB',(2280,1080),(10,20,30))
        image.save(a)
        ImageDraw.Draw(image).rectangle((80,290,280,305),fill=(230,220,200))
        image.save(b)
        image.save(c)
        self.assertGreater(crop_delta(a,b,box),.003)
        self.assertEqual(crop_delta(b,c,box),0)
        Image.new('RGB',(1140,540)).save(c)
        with self.assertRaises(ValueError):
            crop_delta(b,c,box)


    def test_sound_startup_preserves_original_gate(self):
        calls = []
        def adb(*args, **kw):
            calls.append((args, kw))
            return b'All broadcast queues are idle!'
        def string(*args):
            return {('shell','pidof','test.game'):'',
                    ('shell','getprop','sys.boot_completed'):'1',
                    ('shell','getprop','init.svc.bootanim'):'stopped',
                    ('shell','dumpsys','window','displays'):'mCurrentFocus=Window{home}'}[args]
        digest = settle_sound_install(self.root,'test.game',adb,string,lambda _:None,settle_install)
        self.assertEqual(calls, [(('shell','am','wait-for-broadcast-idle'),{'timeout':120})])
        self.assertEqual(digest,hashlib.sha256((self.root/'startup-preflight.json').read_bytes()).hexdigest())
        self.assertEqual(len(json.loads((self.root/'startup-preflight.json').read_text())['samples']),3)
        self.assertEqual(json.loads((self.root/'sound-startup-wait.json').read_text())[0]['status'],'returned')

    def test_sound_startup_timeout_still_fails(self):
        calls = []
        def adb(*args, **kw):
            calls.append((args, kw))
            raise subprocess.TimeoutExpired(args,kw['timeout'])
        with self.assertRaises(subprocess.TimeoutExpired):
            settle_sound_install(self.root,'test.game',adb,lambda *_:self.fail('sample after timeout'),lambda _:None,settle_install)
        self.assertEqual(len(calls),1)
        self.assertEqual(json.loads((self.root/'sound-startup-wait.json').read_text())[0]['status'],'timeout')
        self.assertEqual(json.loads((self.root/'startup-preflight.json').read_text())['samples'],[])

    def test_sound_startup_invalid_idle_or_focus_still_fails(self):
        with self.assertRaisesRegex(ValueError,'broadcasts did not settle'):
            settle_sound_install(self.root,'test.game',lambda *a,**k:b'Not idle',lambda *_:self.fail('sample before idle'),lambda _:None,settle_install)
        def string(*args):
            return {('shell','pidof','test.game'):'1234',
                    ('shell','getprop','sys.boot_completed'):'1',
                    ('shell','getprop','init.svc.bootanim'):'stopped',
                    ('shell','dumpsys','window','displays'):'mCurrentFocus=Window{test.game}'}[args]
        with self.assertRaisesRegex(ValueError,'did not stabilize'):
            settle_sound_install(self.root,'test.game',lambda *a,**k:b'All broadcast queues are idle!',string,lambda _:None,settle_install)
        self.assertEqual(len(json.loads((self.root/'startup-preflight.json').read_text())['samples']),12)


if __name__ == '__main__':
    unittest.main()
