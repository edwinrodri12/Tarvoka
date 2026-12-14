"""Synthetic pixel and action fixtures; actual archived replay is separate."""
import io
import json
import unittest
from zipfile import ZipFile
from PIL import Image, ImageDraw

from android_egl_visual_replay import (VIEWPORT, HUD, compute, decode, difference,
    replay_actions, replay_frames, REFS, require_surface)
from audit_android_egl_archives import FRAMES, TOUCHES
from android_lifecycle_diagnostics import PACKAGE


def png(rgb):
    buffer = io.BytesIO()
    rgb.save(buffer, format='PNG')
    return buffer.getvalue()


def scene(kind):
    # Neutral varied full-screen background, with only the specific region
    # markers expected by the historical fixed-map predicates.
    im = Image.new('RGB',VIEWPORT)
    draw = ImageDraw.Draw(im)
    for y in range(0,1080,30):
        for x in range(0,2280,30):
            v = 20 + (x//30*11+y//30*17)%100
            draw.rectangle((x,y,x+29,y+29), fill=(v,v,v))
    gold = (225,185,60)
    if kind == 'battle':
        draw.rectangle((350,100,1930,980),fill=(45,145,60))
        draw.rectangle((850,12,940,85),fill=gold)
        for box in HUD.values():
            draw.rectangle(box,fill=gold)
    elif kind == 'command':
        draw.rectangle((15,12,300,85),fill=gold)
        draw.rectangle((45,310,250,410),fill=gold)
    else:
        draw.rectangle((15,12,35,85),fill=gold)
    return im


def archive(files):
    stream = io.BytesIO()
    with ZipFile(stream,'w') as z:
        for name, data in files.items():
            z.writestr(name,data)
    stream.seek(0)
    return ZipFile(stream)


class VisualReplayTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.images = {k:scene(k) for k in ('home','battle','command')}
        cls.raw = {k:png(v) for k,v in cls.images.items()}
        cls.black = png(Image.new('RGB',VIEWPORT))

    def test_actual_predicates_and_recovered_image(self):
        home,battle,command = (self.images[k] for k in ('home','battle','command'))
        compute(self.raw['home'],'launch',None)
        self.assertGreaterEqual(compute(self.raw['battle'],'battle-initial',home)['delta'],.15)
        result = compute(self.raw['command'],'command',battle)
        self.assertEqual(set(result['hud_clear']),set(HUD))
        self.assertEqual(compute(self.raw['battle'],'battle-resumed',battle)['delta'],0.)
        self.assertGreater(difference(home,battle),.15)

    def test_blank_and_wrong_screens_rejected(self):
        for raw,stage,ref in ((self.black,'launch',None),(self.raw['command'],'launch',None),
            (self.raw['home'],'battle-initial',self.images['home']),
            (self.raw['battle'],'command',self.images['battle'])):
            with self.subTest(stage=stage), self.assertRaises(ValueError):compute(raw,stage,ref)

    def test_png_size_format_and_hud_overlap(self):
        stream = io.BytesIO(); self.images['home'].save(stream,format='JPEG')
        for raw in (stream.getvalue(),png(Image.new('RGB',(640,360)))):
            with self.assertRaises(ValueError):decode(raw)
        cmd = self.images['command'].copy()
        for box in HUD.values():
            cmd.paste(self.images['battle'].crop(box),box)
        with self.assertRaisesRegex(ValueError,'overlaps command'):
            compute(png(cmd),'command',self.images['battle'])

    def frames(self):
        files,final = {},{}
        for stage in FRAMES:
            kind = 'battle' if stage.startswith('battle-') else 'command' if stage == 'command' else 'home'
            raw = self.raw[kind]
            reference = final.get(REFS[stage][0])
            receipt = compute(raw,stage,reference)
            rows = []
            if stage == 'launch':
                name = stage+'-attempt-01.png';files['android/'+name]=self.black
                rows.append(dict(file=name,status='REJECT'))
            for i in range(len(rows)+1,len(rows)+3):
                name=f'{stage}-attempt-{i:02d}.png';files['android/'+name]=raw
                rows.append(dict(file=name,status='READY',**receipt))
            files['android/'+stage+'.png']=raw
            files['android/'+stage+'-trace.json']=json.dumps(rows).encode()
            final[stage]=self.images[kind]
        return files

    def test_full_pixel_replay_and_receipt_mutation(self):
        files = self.frames()
        with archive(files) as z:
            self.assertEqual(replay_frames(z),dict(accepted_frames=20,rejected_frames=1,hud_regions=4,resumed_delta=0.))
        key='android/battle-first-trace.json'; rows=json.loads(files[key]);rows[0]['surface']['map_green']=0.
        files[key]=json.dumps(rows).encode()
        with archive(files) as z,self.assertRaisesRegex(ValueError,'metrics disagree'):replay_frames(z)

    def test_false_rejection_is_not_accepted(self):
        files=self.frames();files['android/launch-attempt-01.png']=self.raw['home']
        with archive(files) as z,self.assertRaisesRegex(ValueError,'Rejected frame passes'):replay_frames(z)

    def actions(self):
        component=PACKAGE+'/com.godot.game.GodotApp'
        files={'android/launcher.txt':component.encode(),
               'android/background-activities.txt':b'topResumedActivity=ActivityRecord{launcher/.Home}',
               'final-activities.txt':('topResumedActivity=ActivityRecord{'+component+'}').encode(),
               'android/events.txt':b'normal', 'final-events.txt':b'normal','android/final-logcat.txt':b'normal'}
        ref={'points':{name:[.5,.25] for name in TOUCHES}}
        for name in TOUCHES:
            physical=[2216,60] if name=='menu_after_first' else [1140,270]
            pid='200' if name in ('home_relaunch','end_relaunch') else '100'
            files['android/'+name+'-tap.json']=json.dumps(dict(control=name,desktop_normalized=[.5,.25],physical=physical,pid=pid)).encode()
            for phase in ('before','after'):files['android/'+name+'-'+phase+'-tap.png']=self.raw['home']
        return files,ref

    def test_action_replay_and_mutations(self):
        files,ref=self.actions()
        with archive(files) as z:
            self.assertEqual(replay_actions(z,ref,'100','200')['touch_receipts'],8)
        key='android/menu_after_first-tap.json'
        for field,value in (('physical',[1140,270]),('pid','999'),('control','home')):
            changed=dict(files);row=json.loads(files[key]);row[field]=value;changed[key]=json.dumps(row).encode()
            with archive(changed) as z,self.assertRaisesRegex(ValueError,'Touch receipt mismatch'):replay_actions(z,ref,'100','200')
        for key,value in (('android/background-activities.txt',files['final-activities.txt']),
                          ('final-events.txt',('am_anr '+PACKAGE).encode()),
                          ('android/final-logcat.txt',b'SCRIPT ERROR: unexpected')):
            changed=dict(files,**{key:value})
            with archive(changed) as z,self.assertRaises(ValueError):replay_actions(z,ref,'100','200')


if __name__ == '__main__':
    unittest.main()
