import hashlib
from pathlib import Path
import tempfile
import unittest
from PIL import Image
from a06_contact_sheet import GROUPS, render

class SheetTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.folder = root / 'evidence'
        self.folder.mkdir()
        self.output = root / 'review.png'
        self.result = {'status':'coverage_pass', 'source_commit':'a'*40, 'rgba_sha256':{}, 'budgets':{str(n):{'triangles':t} for n,t in ((6,2000),(8,3000),(13,5500))}}
        for i, tag in enumerate(tag for _, _, tags in GROUPS for tag in tags):
            image = Image.new('RGBA', (128,96), (i,100,200,255))
            image.save(self.folder / (tag+'.png'))
            self.result['rgba_sha256'][tag] = hashlib.sha256(image.tobytes()).hexdigest()

    def test_complete(self):
        report = render(self.folder, self.result, self.output,160,100)
        self.assertEqual(report['frames'],38)
        self.assertFalse(report['artistic_approval'])
        self.assertFalse(report['identical_lod_images'])
        self.assertEqual(len(list(self.folder.glob('*.png'))),38)
        with Image.open(self.output) as image:
            self.assertEqual(image.size[0],1216)
            self.assertGreater(image.size[1],1000)

    def test_changed_frame(self):
        Image.new('RGBA',(128,96)).save(self.folder/'a06_front.png')
        with self.assertRaisesRegex(ValueError,'changed after audit'):
            render(self.folder,self.result,self.output,160,100)
        self.assertFalse(self.output.exists())

    def test_missing_audit(self):
        self.result['status']='failure'
        with self.assertRaisesRegex(ValueError,'coverage audit'):
            render(self.folder,self.result,self.output)

    def test_no_pollution(self):
        with self.assertRaisesRegex(ValueError,'outside original'):
            render(self.folder,self.result,self.folder/'derived.png')

    def test_lod_duplicate_warning(self):
        (self.folder/'lod_8.png').write_bytes((self.folder/'lod_6.png').read_bytes())
        self.result['rgba_sha256']['lod_8']=self.result['rgba_sha256']['lod_6']
        report=render(self.folder,self.result,self.output,160,100)
        self.assertTrue(report['identical_lod_images'])

if __name__ == '__main__':
    unittest.main()
