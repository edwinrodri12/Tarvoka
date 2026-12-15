"""Synthetic full-evidence fixtures, not Godot or artistic approval."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from PIL import Image
import a03_verify_full_native_receipt as v


class ReceiptTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.out = self.root/'build/qa/a03-complete'
        self.frames = self.root/'build/qa/a03-v1'
        self.out.mkdir(parents=True)
        self.frames.mkdir(parents=True)
        names = v.source_files(self.root) | {'scripts/ui/A03LoiteringArtV1.gd'} | {'tests/'+n+'.gd' for n in v.CROSS}
        for name in names:
            path = self.root/name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name)
        self.git('init','-q')
        self.git('add','scripts','tests','tools')
        self.git('-c','user.name=QA','-c','user.email=qa@example.invalid','commit','-qm','fixture')
        self.commit = self.git('rev-parse','HEAD')
        self.primary = dict(source_commit=self.commit,status='v16_review_native_pass',suites=list(v.ORIGINAL),art_frames=28,source_sha256={n:v.sha(self.root/n) for n in v.source_files(self.root)},**dict.fromkeys(v.FLAGS,False))
        self.native = dict(source_commit=self.commit,revision='1.6.0',failures=0,variants=27,inventory=v.INVENTORY,artistic_approval=False,frames={})
        self.audit = dict(source_commit=self.commit,status='native_evidence_pass',artistic_approval=False,rgba_sha256={})
        for i, tag in enumerate(sorted(v.FRAMES)):
            if tag in ('faction_restored','idle_d0'):
                continue
            im = Image.new('RGBA',(40,40))
            im.putdata([(n%256,(n+i)%256,i,255) for n in range(1600)])
            self.write_frame(tag,im.resize((960,720),Image.Resampling.NEAREST))
        with Image.open(self.frames/'faction_0.png') as im:
            for tag in ('faction_restored','idle_d0'):
                self.write_frame(tag,im.copy())
        for filename,names in (('outcomes.tsv',v.ORIGINAL),('concurrent-outcomes.tsv',v.CROSS)):
            (self.out/filename).write_text(''.join(n+'\t0\n' for n in names))
        (self.out/'concurrent-source.txt').write_text(self.commit+'\n')
        for i,(name,marker) in enumerate(zip(v.ORIGINAL+v.CROSS,v.MARKERS)):
            suffix=' 10 checks' if i in (1,2,3) else (' passed' if i>=8 else '')
            (self.out/(name+'.log')).write_text(marker+suffix+'\n')
        self.write_docs()

    def git(self,*args):
        return subprocess.check_output(['git','-C',str(self.root),*args],text=True).strip()

    def write_frame(self,tag,image):
        path=self.frames/(tag+'.png')
        image.save(path)
        self.native['frames'][tag]=dict(width=image.width,height=image.height,png_sha256=v.sha(path))
        self.audit['rgba_sha256'][tag]=hashlib.sha256(image.tobytes()).hexdigest()

    def write_docs(self):
        for p,doc in ((self.out/'receipt.json',self.primary),(self.frames/'receipt.json',self.native),(self.frames/'audit.json',self.audit)):
            p.write_text(json.dumps(doc))

    def check_rejected(self,message):
        self.write_docs()
        with self.assertRaisesRegex(ValueError,message):
            v.verify(self.root,self.commit)

    def test_valid(self):
        r=v.verify(self.root,self.commit)
        self.assertEqual(r['suites'],list(v.ORIGINAL+v.CROSS))
        self.assertEqual(sum(k.endswith('.png') for k in r['sha256']),28)
        self.assertFalse(r['artistic_approval'])

    def test_missing_source(self):
        self.primary['source_sha256'].pop('scripts/ui/A03LoiteringArtV1.gd')
        self.check_rejected('Source inventory')

    def test_wrong_decoded_hash(self):
        self.audit['rgba_sha256']['front']='0'*64
        self.check_rejected('Decoded capture')

    def test_wrong_dimensions(self):
        self.write_frame('front',Image.new('RGBA',(20,20)))
        self.check_rejected('dimensions')

    def test_duplicate_factions(self):
        with Image.open(self.frames/'faction_0.png') as im:
            self.write_frame('faction_1',im.copy())
        self.check_rejected('Duplicate factions')

    def test_no_restoration(self):
        with Image.open(self.frames/'faction_1.png') as im:
            self.write_frame('faction_restored',im.copy())
        self.check_rejected('Restoration')

    def test_forged_primary_approval(self):
        del self.primary['android_runtime_tested']
        self.check_rejected('primary approval')

    def test_cross_failure(self):
        (self.out/'concurrent-outcomes.tsv').write_text('failed\t1\n')
        self.check_rejected('Suite failure')

    def test_cross_error_after_pass(self):
        with (self.out/(v.CROSS[-1]+'.log')).open('a') as f:
            f.write('SCRIPT ERROR: after pass\n')
        self.check_rejected('runtime error')

    def test_fake_pass_prefix(self):
        (self.out/(v.ORIGINAL[0]+'.log')).write_text(v.MARKERS[0]+' fake\n')
        self.check_rejected('Missing pass')

    def test_zero_checks(self):
        (self.out/(v.ORIGINAL[1]+'.log')).write_text(v.MARKERS[1]+' 0 checks\n')
        self.check_rejected('Missing pass')

    def test_wrong_cross_commit(self):
        (self.out/'concurrent-source.txt').write_text('0'*40)
        self.check_rejected('Wrong concurrent revision')

    def test_changed_capture(self):
        with (self.frames/'front.png').open('ab') as f:
            f.write(b'changed')
        self.check_rejected('Capture changed')

    def test_dirty_checkout(self):
        (self.root/'scripts/ui/A03LoiteringArtV1.gd').write_text('changed')
        self.check_rejected('Dirty tracked')


if __name__=='__main__':
    unittest.main()
