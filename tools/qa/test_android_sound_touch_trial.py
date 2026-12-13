import json
from pathlib import Path
import tempfile
import unittest
from PIL import Image, ImageDraw
from android_sound_touch_trial import load_reference, point, parse_config, crop_delta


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


if __name__ == '__main__':
    unittest.main()
