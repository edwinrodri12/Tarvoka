"""Synthetic end-to-end receipt tests; real archived runs are replayed separately."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw
from check_android_menu_identity import TEMPLATES, unpack_mask
from audit_android_active_battle_artifacts import APK, SAVES, STAGES, TAPS, VIEWPORT, audit, digest, difference, screenshot

CHECKOUT = 'a'*40


def write(path, data):
    path.write_text(json.dumps(data))


def read(path):
    return json.loads(path.read_text())


def render(target):
    image = Image.new('RGB', VIEWPORT, (10,20,32))
    if target == 'battle':
        draw = ImageDraw.Draw(image)
        draw.rectangle((350,100,1930,980), fill=(30,100,45))
        draw.rectangle((900,20,1250,50), fill=(240,195,40))
    else:
        for _,box,color,size,encoded in TEMPLATES[target]:
            mask = Image.new('L',size)
            for xy in unpack_mask(encoded,size):
                mask.putpixel(xy,255)
            mask = mask.resize((box[2]-box[0],box[3]-box[1]),Image.Resampling.NEAREST)
            image.paste((235,235,235) if color == 'white' else (240,195,40),box,mask)
    return image


class BattleAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.apk,self.archive = self.base/'apk', self.base/'archive'
        self.root = self.archive/'android'
        self.apk.mkdir()
        self.root.mkdir(parents=True)
        (self.apk/APK).write_bytes(b'synthetic apk')
        sha = digest(self.apk/APK)
        for folder in (self.apk,self.archive):
            (folder/'source_commit.txt').write_text(CHECKOUT)
            (folder/'apk.sha256').write_text(f'{sha}  {APK}\n')
        points = {k:[.5,.5] for k in TAPS}
        states = {k:{'version':1,'faction':0,'winner':-1,'units':[{'hp':i+1}]}
                  for i,k in enumerate(('initial','after_first','after_second','after_third'))}
        ref = dict(schema=1,canvas=[1520,720],physical=list(VIEWPORT),points=points,**states)
        write(self.archive/'battle-reference.json',ref)
        refsha = digest(self.archive/'battle-reference.json')
        shutil.copyfile(self.archive/'battle-reference.json',self.apk/'battle-reference.json')
        for folder in (self.apk,self.archive):
            (folder/'battle-reference.sha256').write_text(f'{refsha}  battle-reference.json\n')
        saves = {}
        for key,(name,state) in SAVES.items():
            path = self.root/(name+'.json')
            write(path,ref[state])
            saves[key] = digest(path)
        write(self.root/'active-battle-receipt.json',dict(status='PASS',original_pid='123',cold_pid='456',apk_sha256=sha,saves=saves,physical_phone=False))
        for target in ('home','command','battle'):
            render(target).save(self.base/(target+'.png'))
        frames = {}
        for stage,reference in STAGES.items():
            target = 'home' if stage in ('launch','cold-home') else 'command' if stage == 'command' else 'battle'
            frame = self.base/(target+'.png')
            frames[stage] = screenshot(frame,target)
            delta = difference(frames[reference],frames[stage]) if reference else None
            rows = []
            for i in range(1,3):
                name = f'{stage}-attempt-{i:02d}.png'
                shutil.copyfile(frame,self.root/name)
                rows.append(dict(file=name,status='READY',evidence=dict(sha256=digest(frame),width=2280,height=1080),delta=delta))
            shutil.copyfile(frame,self.root/(stage+'.png'))
            write(self.root/(stage+'-trace.json'),rows)
        for name,target in TAPS.items():
            write(self.root/(name+'-tap.json'),dict(control=name,desktop_normalized=points[name],physical=[2216,60] if name == 'menu_after_first' else [1140,540],pid='456' if name in ('home_relaunch','end_relaunch') else '123'))
            for when in ('before','after'):
                shutil.copyfile(self.base/(target+'.png'),self.root/f'{name}-{when}-tap.png')
        (self.root/'background-activities.txt').write_text('topResumedActivity=launcher/.Home')
        (self.root/'events.txt').write_text('')
        (self.root/'final-logcat.txt').write_text('')

    def test_valid(self):
        result = audit(CHECKOUT,self.apk,self.archive,True)
        self.assertEqual(result['status'],'PASS')
        self.assertEqual(len(result['frames']),10)
        self.assertEqual(result['taps'],8)

    def test_tampering(self):
        mutations = [
            (self.root/'first-manual.json', lambda p: write(p,{'wrong':True})),
            (self.root/'menu_after_first-tap.json', lambda p: write(p,dict(read(p),physical=[2135,61]))),
            (self.root/'command-attempt-01.png', lambda p: shutil.copyfile(self.base/'battle.png',p)),
            (self.root/'command.png', lambda p: shutil.copyfile(self.base/'home.png',p)),
            (self.root/'save-before-tap.png', lambda p: shutil.copyfile(self.base/'home.png',p)),
            (self.root/'active-battle-receipt.json', lambda p: write(p,dict(read(p),cold_pid='123'))),
            (self.root/'battle-resumed-trace.json', lambda p: write(p,[dict(r,delta=.1) for r in read(p)])),
            (self.root/'background-activities.txt', lambda p: p.write_text('topResumedActivity=com.edwinrodri12.tarvoka.playableqa/.Game')),
            (self.root/'events.txt', lambda p: p.write_text('am_anr com.edwinrodri12.tarvoka.playableqa')),
            (self.archive/'battle-reference.sha256', lambda p: p.write_text('bad')),
        ]
        for path,mutate in mutations:
            with self.subTest(path=path.name):
                original = path.read_bytes()
                try:
                    mutate(path)
                    with self.assertRaises(ValueError):
                        audit(CHECKOUT,self.apk,self.archive,True)
                finally:
                    path.write_bytes(original)


if __name__ == '__main__':
    unittest.main(verbosity=2)
