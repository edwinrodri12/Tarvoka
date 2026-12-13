"""Synthetic and negative navigation controls; no renderer certification."""
import hashlib
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from PIL import Image
from check_android_menu_identity import TEMPLATES, VIEWPORT, unpack_mask
from check_android_battle_navigation import STAGES, TAPS, audit, stage_identity, tap_identity


def render(target):
    image = Image.new('RGB', VIEWPORT, (10,20,32))
    for _, box, color, size, encoded in TEMPLATES[target]:
        mask = Image.new('L', size)
        for xy in unpack_mask(encoded, size):
            mask.putpixel(xy, 255)
        mask = mask.resize((box[2]-box[0], box[3]-box[1]), Image.Resampling.NEAREST)
        image.paste((235,235,235) if color == 'white' else (240,195,40), box, mask)
    return image


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class BattleNavigationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for target in TEMPLATES:
            render(target).save(self.root/('fixture-'+target+'.png'))
        for stage,target in STAGES.items():
            rows = []
            for i in (1,2):
                name = f'{stage}-attempt-{i:02d}.png'
                shutil.copyfile(self.root/('fixture-'+target+'.png'),self.root/name)
                rows.append(dict(file=name,status='READY',evidence={'sha256':digest(self.root/name)}))
            shutil.copyfile(self.root/('fixture-'+target+'.png'),self.root/(stage+'.png'))
            (self.root/(stage+'-trace.json')).write_text(json.dumps(rows))
        for control,target in TAPS.items():
            shutil.copyfile(self.root/('fixture-'+target+'.png'),self.root/(control+'-before-tap.png'))

    def test_valid_archive(self):
        result = audit(self.root)
        self.assertEqual(result['status'],'PASS')
        self.assertEqual(set(result['stages']),set(STAGES))
        self.assertEqual(set(result['pre_taps']),set(TAPS))

    def test_wrong_screen_at_each_tap(self):
        for control,target in TAPS.items():
            for wrong in set(TEMPLATES)-{target}:
                with self.subTest(control=control,wrong=wrong):
                    with self.assertRaises(ValueError):
                        tap_identity(self.root/('fixture-'+wrong+'.png'),control)

    def test_wrong_screen_at_each_stage(self):
        for stage,target in STAGES.items():
            for wrong in set(TEMPLATES)-{target}:
                with self.subTest(stage=stage,wrong=wrong), self.assertRaises(ValueError):
                    stage_identity(self.root/('fixture-'+wrong+'.png'),stage)

    def test_inapplicable_controls_do_not_claim_identity(self):
        self.assertIsNone(stage_identity(self.root/'fixture-home.png','battle-first'))
        self.assertIsNone(tap_identity(self.root/'fixture-home.png','end_initial'))

    def test_consistent_wrong_image_and_digest_still_rejected(self):
        root = self.root
        path = root/'command-attempt-01.png'
        shutil.copyfile(root/'fixture-settings.png',path)
        trace = root/'command-trace.json'
        rows = json.loads(trace.read_text())
        rows[0]['evidence']['sha256'] = digest(path)
        trace.write_text(json.dumps(rows))
        with self.assertRaisesRegex(ValueError,'Unexpected command header'):
            audit(root)

    def test_transient_wrong_pre_tap_rejected(self):
        shutil.copyfile(self.root/'fixture-home.png', self.root/'save-before-tap.png')
        with self.assertRaisesRegex(ValueError,'Unexpected command header'):
            audit(self.root)

    def test_receipt_and_final_tampering(self):
        root = self.root
        p = root/'cold-home-trace.json'
        original = p.read_text()
        for field,value in [('file','../other.png'),('status','REJECT'),('evidence',{'sha256':'0'*64})]:
            rows = json.loads(original)
            rows[-2][field] = value
            p.write_text(json.dumps(rows))
            with self.subTest(field=field),self.assertRaises(ValueError):
                audit(root)
        p.write_text(original)
        shutil.copyfile(root/'fixture-settings.png',root/'cold-home.png')
        with self.assertRaisesRegex(ValueError,'Final navigation frame'):
            audit(root)


if __name__ == '__main__':
    unittest.main(verbosity=2)
